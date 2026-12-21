import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Billing Security Deposit Ledger screen (`Collect`, `Refund`, and Stage 2 Refunds per Order).
class BillingDepositsScreen extends StatefulWidget {
  const BillingDepositsScreen({super.key});

  @override
  State<BillingDepositsScreen> createState() => _BillingDepositsScreenState();
}

class _BillingDepositsScreenState extends State<BillingDepositsScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _filter = 'action'; // 'action' | 'all' | 'held'
  String _query = '';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;
  String? _openingOrderCode;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<DepositLedgerModel> _deposits = const [];
  Map<String, OrderWorkflowModel> _closedWorkflows = const {};

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final username = controller.session.username;
    final version = controller.dataVersion;
    if (!_initialized ||
        username != _lastUsername ||
        version != _lastDataVersion) {
      final userChanged = !_initialized || username != _lastUsername;
      _initialized = true;
      _lastUsername = username;
      _lastDataVersion = version;

      if (!controller.isAuthenticated || controller.role != NexusRole.billing) {
        Future.microtask(() {
          if (!mounted) return;
          _loadSeq++;
          setState(() {
            _deposits = const [];
            _closedWorkflows = const {};
            _loading = false;
            _hasLoaded = false;
            _error = null;
          });
        });
      } else {
        Future.microtask(() {
          if (!mounted) return;
          if (userChanged) {
            _hasLoaded = false;
            _error = null;
          }
          _load();
        });
      }
    }
  }

  Future<void> _load() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.billing) {
      return;
    }
    final seq = ++_loadSeq;
    final repo = controller.repository;
    if (!_hasLoaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await repo.listDeposits(
        query: _query.trim().isEmpty ? null : _query.trim(),
      );
      if (!mounted || seq != _loadSeq) return;

      final closedTargets = list
          .where((d) =>
              d.orderStatus == 'Cancelled' || d.orderStatus == 'NotFeasible')
          .toList();
      final wfMap = <String, OrderWorkflowModel>{};
      if (closedTargets.isNotEmpty) {
        await Future.wait(
          closedTargets.map((d) async {
            try {
              final wf = await repo.getOrderWorkflow(d.orderCode);
              wfMap[d.orderCode] = wf;
            } catch (_) {
              // Ignore per-order workflow fetch failure on deposit list.
            }
          }),
        );
      }
      if (!mounted || seq != _loadSeq) return;

      setState(() {
        _deposits = list;
        _closedWorkflows = wfMap;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load deposit ledger. Please try again.';
      if (_hasLoaded) {
        setState(() => _loading = false);
        showNexusToast(context, msg, isError: true);
      } else {
        setState(() {
          _loading = false;
          _error = msg;
        });
      }
    }
  }

  Future<void> _onMutated() async {
    final controller = NexusScope.read(context);
    controller.notifyDataChanged();
    _lastDataVersion = controller.dataVersion;
    await _load();
  }

  void _onSearchChanged(String value) {
    setState(() {
      if (value.trim().isNotEmpty &&
          _query.trim().isEmpty &&
          _filter == 'action') {
        _filter = 'all';
      }
      _query = value;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _load);
  }

  double _refundableExtraFor(DepositLedgerModel dep) {
    final wf = _closedWorkflows[dep.orderCode];
    if (wf == null) return 0.0;
    return roundUsd(
      (wf.additionalChargePaid - wf.additionalChargeRefunded)
          .clamp(0.0, double.infinity),
    );
  }

  bool _canRefundDeposit(DepositLedgerModel dep) => dep.refundableAmount > 0;

  bool _canCollectLegacy(DepositLedgerModel dep) =>
      dep.orderStatus == 'Feasible' &&
      dep.accountId == null &&
      dep.remainingToCollect > 0;

  bool _isActionNeeded(DepositLedgerModel dep) =>
      _canRefundDeposit(dep) ||
      _canCollectLegacy(dep) ||
      _refundableExtraFor(dep) > 0;

  int _depositPriority(DepositLedgerModel dep) {
    if (_canRefundDeposit(dep)) return 0;
    if (_refundableExtraFor(dep) > 0) return 1;
    if (_canCollectLegacy(dep)) return 2;
    return 3;
  }

  Future<void> _openDepositOrderDetail(DepositLedgerModel dep) async {
    if (_openingOrderCode != null) return;
    final cached = _closedWorkflows[dep.orderCode];
    if (cached != null) {
      await showOrderDetailSheet(
        context,
        cached.order,
        fetchLiveDetail: false,
        hideEmptyTimeline: true,
        onUpdated: _onMutated,
      );
      return;
    }
    setState(() => _openingOrderCode = dep.orderCode);
    try {
      final wf =
          await NexusScope.read(context).repository.getOrderWorkflow(dep.orderCode);
      if (!mounted) return;
      setState(() => _openingOrderCode = null);
      await showOrderDetailSheet(
        context,
        wf.order,
        fetchLiveDetail: false,
        hideEmptyTimeline: true,
        onUpdated: _onMutated,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _openingOrderCode = null);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to load order ${dep.orderCode}.',
        isError: true,
      );
    }
  }

  void _showDepositDetailSheet(DepositLedgerModel dep) {
    final canRefund = _canRefundDeposit(dep);
    final canCollectLegacy = _canCollectLegacy(dep);
    final closedWf = _closedWorkflows[dep.orderCode];
    final refundableExtra = _refundableExtraFor(dep);
    final discountAmount = roundUsd(
      (dep.grossDeposit - dep.requiredAmount).clamp(0.0, double.infinity),
    );

    showNexusBottomSheet<void>(
      context,
      title: 'Deposit ${dep.orderCode}',
      subtitle:
          '${dep.customerName} · ${friendlyOrderStatusLabel(dep.orderStatus)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ServiceTypeBadge(type: dep.type),
                    StatusPill.forStatus(dep.status),
                    CopyableCodeBadge(rawCode: dep.orderCode, label: 'Order'),
                    if (dep.accountId != null)
                      CopyableCodeBadge(
                        rawCode: dep.accountId!,
                        displayCode: formatAccountId(dep.accountId!),
                        label: 'Account',
                      ),
                  ],
                ),
                const Divider(height: 18),
                _DepositDetailLine(
                  'Account',
                  dep.accountId != null
                      ? formatAccountId(dep.accountId!)
                      : 'Not activated',
                ),
                _DepositDetailLine(
                  'Gross Deposit',
                  formatUsd(dep.grossDeposit),
                ),
                _DepositDetailLine(
                  'Deposit Discount (${dep.bulkDiscountPercent}%)',
                  formatUsd(discountAmount),
                ),
                _DepositDetailLine(
                  'Required Deposit',
                  formatUsd(dep.requiredAmount),
                ),
                _DepositDetailLine(
                  'Verified Collected',
                  formatUsd(dep.collectedAmount),
                ),
                _DepositDetailLine(
                  'Already Refunded',
                  formatUsd(dep.refundedAmount),
                ),
                _DepositDetailLine(
                  'Held Balance',
                  formatUsd(dep.balanceHeld),
                  bold: true,
                ),
                _DepositDetailLine(
                  'Remaining to Collect',
                  formatUsd(dep.remainingToCollect),
                ),
                _DepositDetailLine(
                  'Refundable Now',
                  formatUsd(dep.refundableAmount),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'DEPOSIT HISTORY (${dep.transactions.length})',
              style: NexusTextStyles.eyebrow(),
            ),
          ),
          if (dep.transactions.isEmpty)
            const BentoEmptyCard(
              icon: CupertinoIcons.doc_text,
              iconColor: NexusColors.neutralPurpleText,
              iconBackground: NexusColors.neutralPurpleBg,
              title: 'No Verified Transactions',
              subtitle: 'No verified deposit receipts or refunds recorded yet.',
            )
          else
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < dep.transactions.length; i++) ...[
                    _DepositTransactionRow(tx: dep.transactions[i]),
                    if (i != dep.transactions.length - 1)
                      const Divider(height: 1, indent: 14, endIndent: 14),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (canRefund || canCollectLegacy) ...[
            NexusPrimaryButton(
              label: canRefund
                  ? 'Refund ${formatUsd(dep.refundableAmount)}'
                  : 'Collect ${formatUsd(dep.remainingToCollect)}',
              compact: true,
              color: canRefund
                  ? NexusColors.retailButtonBg
                  : NexusColors.billingAccent,
              icon: canRefund
                  ? CupertinoIcons.arrow_uturn_left_circle_fill
                  : CupertinoIcons.money_dollar_circle_fill,
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pop();
                _showDepositActionSheet(dep, isRefund: canRefund);
              },
            ),
            const SizedBox(height: 8),
          ],
          if (closedWf != null && refundableExtra > 0) ...[
            NexusSecondaryButton(
              label: 'Refund Extra Fee (${formatUsd(refundableExtra)})',
              compact: true,
              foregroundColor: NexusColors.warningText,
              icon: CupertinoIcons.arrow_uturn_left_circle_fill,
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pop();
                _showStage2RefundSheet(dep, closedWf, refundableExtra);
              },
            ),
            const SizedBox(height: 8),
          ],
          NexusSecondaryButton(
            label: 'View Order',
            compact: true,
            icon: CupertinoIcons.doc_text_search,
            onPressed: () {
              Navigator.of(context, rootNavigator: true).pop();
              _openDepositOrderDetail(dep);
            },
          ),
        ],
      ),
    );
  }

  void _showDepositActionSheet(
    DepositLedgerModel dep, {
    required bool isRefund,
  }) {
    final controller = NexusScope.read(context);
    final maxAmount = roundUsd(
      isRefund ? dep.refundableAmount : dep.remainingToCollect,
    );
    showNexusBottomSheet<void>(
      context,
      title: isRefund
          ? 'Disburse Security Deposit Refund'
          : 'Collect Security Deposit',
      subtitle: 'Order ${dep.orderCode} · ${dep.customerName}',
      child: _DepositActionSheet(
        orderCode: dep.orderCode,
        customerName: dep.customerName,
        maxAmount: maxAmount,
        isRefund: isRefund,
        onCompleted: (submittedAmount, method) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            '${isRefund ? 'Refunded' : 'Collected'} ${formatUsd(submittedAmount)} via ${friendlyMethodLabel(method)}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showStage2RefundSheet(
    DepositLedgerModel dep,
    OrderWorkflowModel wf,
    double refundableExtra,
  ) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Refund Post-Survey Extra Fee',
      subtitle: 'Order ${wf.code} · ${dep.customerName}',
      child: _Stage2RefundSheet(
        orderCode: wf.code,
        customerName: dep.customerName,
        maxAmount: refundableExtra,
        onRefunded: (refundedAmount, method) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            'Refunded ${formatUsd(refundedAmount)} extra fee via ${friendlyMethodLabel(method)}',
          );
          await _onMutated();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sortedDeposits = List<DepositLedgerModel>.of(_deposits)
      ..sort((a, b) => _depositPriority(a).compareTo(_depositPriority(b)));
    final totalHeld = sortedDeposits.fold<double>(
      0,
      (sum, d) => sum + d.balanceHeld,
    );
    final actionNeededCount =
        sortedDeposits.where(_isActionNeeded).length;

    final filteredDeposits = switch (_filter) {
      'action' => sortedDeposits.where(_isActionNeeded).toList(),
      'held' => sortedDeposits.where((d) => d.balanceHeld > 0).toList(),
      _ => sortedDeposits,
    };

    return RefreshIndicator(
      color: NexusColors.billingAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Deposits',
            subtitle: 'Order Security Deposit Ledger & Refunds',
            role: NexusRole.billing,
          ),
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchCtrl,
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                _debounce?.cancel();
                _load();
              },
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search order ID, customer, or phone...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 18,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          _debounce?.cancel();
                          _load();
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: BentoMetricTile(
                    title: 'Total Held',
                    value: formatUsd(totalHeld),
                    subtitle: 'Across active & closing orders',
                    accentColor: NexusColors.billingAccent,
                    onTap: () => setState(() => _filter = 'held'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BentoMetricTile(
                    title: 'Action Needed',
                    value:
                        '$actionNeededCount ${actionNeededCount == 1 ? 'order' : 'orders'}',
                    subtitle: 'Refunds & pending collections',
                    accentColor: NexusColors.warningText,
                    onTap: () => setState(() => _filter = 'action'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          NexusSegmentedPill<String>(
            values: const ['action', 'all', 'held'],
            selected: _filter,
            accentColor: NexusColors.billingAccent,
            labelBuilder: (v) => switch (v) {
              'action' => 'Action Needed',
              'held' => 'Held',
              _ => 'All',
            },
            onChanged: (v) => setState(() => _filter = v),
          ),
          if (_loading && _hasLoaded) ...[
            const SizedBox(height: 10),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: NexusColors.billingAccent,
                backgroundColor: NexusColors.surfaceMuted,
              ),
            ),
            const SizedBox(height: 8),
          ] else
            const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load deposit ledger',
              message: _error!,
              onRetry: _load,
            )
          else if (filteredDeposits.isEmpty)
            BentoEmptyCard(
              icon: CupertinoIcons.shield_lefthalf_fill,
              iconColor: NexusColors.neutralPurpleText,
              iconBackground: NexusColors.neutralPurpleBg,
              title: _filter == 'all' && _query.trim().isEmpty
                  ? 'No deposit entries'
                  : 'No matching deposits',
              subtitle: _filter == 'action'
                  ? 'All security deposits are up to date — no pending refunds or collections.'
                  : _filter == 'held'
                      ? 'No deposits currently hold an active balance.'
                      : 'No deposit ledger entries match your search.',
              action: (_filter != 'all' || _query.trim().isNotEmpty)
                  ? NexusSecondaryButton(
                      label: _query.trim().isNotEmpty
                          ? 'Reset Filters'
                          : 'Show All (${_deposits.length})',
                      compact: true,
                      onPressed: () {
                        final hadQuery = _query.trim().isNotEmpty;
                        _searchCtrl.clear();
                        _debounce?.cancel();
                        setState(() {
                          _query = '';
                          _filter = 'all';
                        });
                        if (hadQuery) {
                          _load();
                        }
                      },
                    )
                  : null,
            )
          else
            for (final dep in filteredDeposits) ...[
              Builder(
                builder: (context) {
                  final canRefund = _canRefundDeposit(dep);
                  final canCollectLegacy = _canCollectLegacy(dep);
                  final closedWf = _closedWorkflows[dep.orderCode];
                  final refundableExtra = _refundableExtraFor(dep);

                  return BentoCard(
                    onTap: () => _showDepositDetailSheet(dep),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BentoHeaderRow(
                          badges: [
                            ServiceTypeBadge(type: dep.type),
                            StatusPill.forStatus(dep.status),
                          ],
                          trailing: dep.bulkDiscountPercent > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: NexusColors.successBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${dep.bulkDiscountPercent}% off',
                                    style: NexusTextStyles.monoCode(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: NexusColors.successText,
                                    ),
                                  ),
                                )
                              : const BentoChevronCircle(),
                        ),
                        const SizedBox(height: 10),
                        Text(dep.customerName,
                            style: NexusTextStyles.sectionTitle()),
                        const SizedBox(height: 2),
                        Text(
                          '${friendlyOrderStatusLabel(dep.orderStatus)} · ${formatLineCount(dep.connectionCount)}',
                          style: NexusTextStyles.caption(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            CopyableCodeBadge(
                                rawCode: dep.orderCode, label: 'Order'),
                            if (dep.accountId != null)
                              CopyableCodeBadge(
                                rawCode: dep.accountId!,
                                displayCode: formatAccountId(dep.accountId!),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: NexusColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: NexusColors.borderSubtle,
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _LedgerCol(
                                    'Gross', formatUsd(dep.grossDeposit)),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _LedgerCol(
                                    'Required', formatUsd(dep.requiredAmount)),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: _LedgerCol(
                                  'Held',
                                  formatUsd(dep.balanceHeld),
                                  color: NexusColors.billingAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (dep.orderStatus == 'Pending') ...[
                          const SizedBox(height: 10),
                          const _DepositGuidanceStrip(
                            text: 'Submit security deposit from Retail Orders',
                          ),
                        ] else if (dep.orderStatus ==
                            'PendingInitialBilling') ...[
                          const SizedBox(height: 10),
                          const _DepositGuidanceStrip(
                            text: 'Waiting for confirmation in Confirm tab',
                          ),
                        ] else if (canRefund || canCollectLegacy) ...[
                          const SizedBox(height: 12),
                          NexusPrimaryButton(
                            label: canRefund
                                ? 'Refund ${formatUsd(dep.refundableAmount)}'
                                : 'Collect ${formatUsd(dep.remainingToCollect)}',
                            compact: true,
                            color: canRefund
                                ? NexusColors.retailButtonBg
                                : NexusColors.billingAccent,
                            icon: canRefund
                                ? CupertinoIcons.arrow_uturn_left_circle_fill
                                : CupertinoIcons.money_dollar_circle_fill,
                            onPressed: () => _showDepositActionSheet(
                              dep,
                              isRefund: canRefund,
                            ),
                          ),
                        ],
                        if (closedWf != null && refundableExtra > 0) ...[
                          const SizedBox(height: 10),
                          NexusSecondaryButton(
                            label:
                                'Refund Extra Fee (${formatUsd(refundableExtra)})',
                            compact: true,
                            foregroundColor: NexusColors.warningText,
                            icon: CupertinoIcons.arrow_uturn_left_circle_fill,
                            onPressed: () => _showStage2RefundSheet(
                              dep,
                              closedWf,
                              refundableExtra,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _DepositActionSheet extends StatefulWidget {
  const _DepositActionSheet({
    required this.orderCode,
    required this.customerName,
    required this.maxAmount,
    required this.isRefund,
    required this.onCompleted,
  });

  final String orderCode;
  final String customerName;
  final double maxAmount;
  final bool isRefund;
  final Future<void> Function(double amount, String method) onCompleted;

  @override
  State<_DepositActionSheet> createState() => _DepositActionSheetState();
}

class _DepositActionSheetState extends State<_DepositActionSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _refCtrl;
  final _noteCtrl = TextEditingController();
  late String _operationId;

  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _operationId = generateOperationId(widget.isRefund ? 'DEPREF' : 'DEPCOL');
    _amountCtrl = TextEditingController(
      text: widget.maxAmount.toStringAsFixed(2),
    );
    _refCtrl = TextEditingController(
      text: widget.isRefund
          ? 'REFUND-${widget.orderCode}'
          : 'DEP-${widget.orderCode}',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _refreshOperationId() {
    _operationId = generateOperationId(widget.isRefund ? 'DEPREF' : 'DEPCOL');
  }

  double? _parsedAmount() {
    final trimmed = _amountCtrl.text.trim();
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) return null;
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite || value <= 0) return null;
    return roundUsd(value);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final submittedAmount = _parsedAmount();
    if (submittedAmount == null || submittedAmount > widget.maxAmount + 0.0001) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    final note = _noteCtrl.text.trim().isNotEmpty
        ? _noteCtrl.text.trim()
        : (widget.isRefund
            ? 'Deposit refund disbursed (${friendlyMethodLabel(_method)})'
            : 'Deposit receipt collected (${friendlyMethodLabel(_method)})');
    setState(() => _submitting = true);
    try {
      if (widget.isRefund) {
        await repo.refundDeposit(
          widget.orderCode,
          amount: submittedAmount,
          method: _method,
          reference: _refCtrl.text.trim(),
          note: note,
          operationId: _operationId,
        );
      } else {
        await repo.collectDeposit(
          widget.orderCode,
          amount: submittedAmount,
          method: _method,
          reference: _refCtrl.text.trim(),
          note: note,
          operationId: _operationId,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCompleted(submittedAmount, _method);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to process deposit action. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRefund = widget.isRefund;
    final accentText =
        isRefund ? NexusColors.warningText : NexusColors.billingAccent;
    final chipBg =
        isRefund ? NexusColors.warningBg : NexusColors.neutralPurpleBg;
    final quickNotes = isRefund
        ? const ['Order cancelled', 'Service not feasible', 'Line terminated']
        : const ['Counter deposit receipt', 'Verified bank slip'];
    final previewAmount = _parsedAmount() ?? widget.maxAmount;

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor:
                  isRefund ? NexusColors.warningBg : NexusColors.neutralPurpleBg,
              borderColor: accentText.withValues(alpha: 0.25),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isRefund ? 'PAYOUT SUMMARY' : 'COLLECTION SUMMARY',
                          style: NexusTextStyles.eyebrow(color: accentText),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.customerName} · ${widget.orderCode}',
                          style: NexusTextStyles.caption(
                            color: NexusColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatUsd(widget.maxAmount),
                    style: NexusTextStyles.metricHero(
                      fontSize: 22,
                      color: accentText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Amount (USD)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _amountCtrl,
                    enabled: !_submitting,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: InputDecoration(
                      prefixText: r'$ ',
                      hintText: widget.maxAmount.toStringAsFixed(2),
                      helperText: isRefund
                          ? 'Max refundable: ${formatUsd(widget.maxAmount)}'
                          : 'Max collectible: ${formatUsd(widget.maxAmount)}',
                    ),
                    onChanged: (_) {
                      _refreshOperationId();
                      setState(() {});
                    },
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Amount is required';
                      if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                        return 'Enter a valid amount (max 2 decimals)';
                      }
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || !parsed.isFinite || parsed <= 0) {
                        return 'Amount must be greater than 0';
                      }
                      if (parsed > widget.maxAmount + 0.0001) {
                        return 'Cannot exceed ${formatUsd(widget.maxAmount)}';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Payment Method', style: NexusTextStyles.caption()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in _methods)
                        ChoiceChip(
                          label: Text(m.$2),
                          selected: _method == m.$1,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          selectedColor: chipBg,
                          side: BorderSide(
                            color: _method == m.$1
                                ? accentText.withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _method == m.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _method == m.$1
                                ? accentText
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) {
                                  HapticFeedback.selectionClick();
                                  _refreshOperationId();
                                  setState(() => _method = m.$1);
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference Code', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: InputDecoration(
                      hintText: isRefund
                          ? 'REFUND-${widget.orderCode}'
                          : 'DEP-${widget.orderCode}',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Reference code is required';
                      if (trimmed.length > 100) return 'Max 100 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isRefund
                        ? 'Disbursement Note (Optional)'
                        : 'Voucher Note (Optional)',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final quick in quickNotes)
                        ActionChip(
                          label: Text(quick),
                          onPressed: _submitting
                              ? null
                              : () {
                                  _noteCtrl.text = quick;
                                  _refreshOperationId();
                                  setState(() {});
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: InputDecoration(
                      hintText: isRefund
                          ? 'Optional reason for deposit refund'
                          : 'Optional collection voucher note',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submit(),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length > 500) return 'Max 500 characters';
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : isRefund
                      ? 'Confirm Refund ${formatUsd(previewAmount)}'
                      : 'Confirm Collection ${formatUsd(previewAmount)}',
              color: isRefund
                  ? NexusColors.retailButtonBg
                  : NexusColors.billingAccent,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _Stage2RefundSheet extends StatefulWidget {
  const _Stage2RefundSheet({
    required this.orderCode,
    required this.customerName,
    required this.maxAmount,
    required this.onRefunded,
  });

  final String orderCode;
  final String customerName;
  final double maxAmount;
  final Future<void> Function(double amount, String method) onRefunded;

  @override
  State<_Stage2RefundSheet> createState() => _Stage2RefundSheetState();
}

class _Stage2RefundSheetState extends State<_Stage2RefundSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Cheque', 'Cheque'),
  ];
  static const _quickNotes = [
    'Order cancelled',
    'Service not feasible',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _refCtrl;
  final _noteCtrl = TextEditingController();
  late String _operationId;

  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _operationId = generateOperationId('RF2');
    _amountCtrl = TextEditingController(
      text: widget.maxAmount.toStringAsFixed(2),
    );
    _refCtrl = TextEditingController(text: 'RF2-${widget.orderCode}');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _refreshOperationId() {
    _operationId = generateOperationId('RF2');
  }

  double? _parsedAmount() {
    final trimmed = _amountCtrl.text.trim();
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) return null;
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite || value <= 0) return null;
    return roundUsd(value);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final refundedAmount = _parsedAmount();
    if (refundedAmount == null || refundedAmount > widget.maxAmount + 0.0001) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    final note = _noteCtrl.text.trim().isNotEmpty
        ? _noteCtrl.text.trim()
        : 'Post-survey extra fee refund disbursed (${friendlyMethodLabel(_method)})';
    setState(() => _submitting = true);
    try {
      await repo.refundFinalPayment(
        widget.orderCode,
        amount: refundedAmount,
        method: _method,
        reference: _refCtrl.text.trim(),
        note: note,
        operationId: _operationId,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onRefunded(refundedAmount, _method);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to refund extra fee. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewAmount = _parsedAmount() ?? widget.maxAmount;
    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.warningBg,
              borderColor: NexusColors.warningText.withValues(alpha: 0.25),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PAYOUT SUMMARY',
                          style: NexusTextStyles.eyebrow(
                            color: NexusColors.warningText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.customerName} · ${widget.orderCode}',
                          style: NexusTextStyles.caption(
                            color: NexusColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatUsd(widget.maxAmount),
                    style: NexusTextStyles.metricHero(
                      fontSize: 22,
                      color: NexusColors.warningText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Amount (USD)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _amountCtrl,
                    enabled: !_submitting,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: InputDecoration(
                      prefixText: r'$ ',
                      hintText: widget.maxAmount.toStringAsFixed(2),
                      helperText:
                          'Max refundable: ${formatUsd(widget.maxAmount)}',
                    ),
                    onChanged: (_) {
                      _refreshOperationId();
                      setState(() {});
                    },
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Amount is required';
                      if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
                        return 'Enter a valid amount (max 2 decimals)';
                      }
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || !parsed.isFinite || parsed <= 0) {
                        return 'Amount must be greater than 0';
                      }
                      if (parsed > widget.maxAmount + 0.0001) {
                        return 'Cannot exceed ${formatUsd(widget.maxAmount)}';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Refund Method', style: NexusTextStyles.caption()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in _methods)
                        ChoiceChip(
                          label: Text(m.$2),
                          selected: _method == m.$1,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          selectedColor: NexusColors.warningBg,
                          side: BorderSide(
                            color: _method == m.$1
                                ? NexusColors.warningText
                                    .withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _method == m.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _method == m.$1
                                ? NexusColors.warningText
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) {
                                  HapticFeedback.selectionClick();
                                  _refreshOperationId();
                                  setState(() => _method = m.$1);
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference Code', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: InputDecoration(
                      hintText: 'RF2-${widget.orderCode}',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Reference code is required';
                      if (trimmed.length > 100) return 'Max 100 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Disbursement Note (Optional)',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final quick in _quickNotes)
                        ActionChip(
                          label: Text(quick),
                          onPressed: _submitting
                              ? null
                              : () {
                                  _noteCtrl.text = quick;
                                  _refreshOperationId();
                                  setState(() {});
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: const InputDecoration(
                      hintText: 'Optional reason for extra fee refund',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submit(),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length > 500) return 'Max 500 characters';
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Refunding...'
                  : 'Confirm Refund ${formatUsd(previewAmount)}',
              color: NexusColors.retailButtonBg,
              icon: CupertinoIcons.arrow_uturn_left_circle_fill,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _DepositDetailLine extends StatelessWidget {
  const _DepositDetailLine(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: bold
                  ? NexusTextStyles.bodyMedium()
                  : NexusTextStyles.caption(),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: NexusTextStyles.monoCode(
                fontSize: bold ? 13.5 : 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DepositTransactionRow extends StatelessWidget {
  const _DepositTransactionRow({required this.tx});

  final DepositTransactionModel tx;

  @override
  Widget build(BuildContext context) {
    final isRefund = tx.kind.toLowerCase().contains('refund');
    final actor =
        (tx.actor != null && tx.actor!.trim().isNotEmpty)
            ? tx.actor!.trim()
            : 'Historical evidence';
    final shopSuffix =
        tx.retailShopId != null ? ' · Shop #${tx.retailShopId}' : '';

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${tx.kind} · ${tx.reference}',
                  style: NexusTextStyles.monoCode(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatUsd(tx.amount),
                style: NexusTextStyles.monoCode(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isRefund
                      ? NexusColors.warningText
                      : NexusColors.successText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${friendlyMethodLabel(tx.method)} · $actor$shopSuffix · ${formatLocalTimestamp(tx.at)}',
            style: NexusTextStyles.caption(),
          ),
          if (tx.note.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(tx.note.trim(), style: NexusTextStyles.body()),
          ],
          const SizedBox(height: 4),
          Text(
            'Collected ${formatUsd(tx.collectedAfter)} · Refunded ${formatUsd(tx.refundedAfter)}'
            '${tx.sourceInvoiceId != null ? ' · Legacy invoice #${tx.sourceInvoiceId}' : ''}',
            style: NexusTextStyles.caption(color: NexusColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _LedgerCol extends StatelessWidget {
  const _LedgerCol(
    this.label,
    this.value, {
    this.color = NexusColors.textPrimary,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: NexusTextStyles.caption()),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: NexusTextStyles.monoCode(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _DepositGuidanceStrip extends StatelessWidget {
  const _DepositGuidanceStrip({
    required this.text,
  });

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: NexusColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: NexusColors.borderSubtle,
          width: 0.75,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              CupertinoIcons.info_circle,
              size: 14,
              color: NexusColors.textSecondary,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: NexusTextStyles.caption(color: NexusColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
