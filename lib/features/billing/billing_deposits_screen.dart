import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Billing Security Deposit Ledger screen (`Collect`, `Refund`, and Stage 2 Refunds per Order).
class BillingDepositsScreen extends StatefulWidget {
  const BillingDepositsScreen({super.key});

  @override
  State<BillingDepositsScreen> createState() => _BillingDepositsScreenState();
}

class _BillingDepositsScreenState extends State<BillingDepositsScreen> {
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<DepositLedgerModel> _deposits = const [];
  Map<String, OrderWorkflowModel> _closedWorkflows = const {};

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
      final list = await repo.listDeposits();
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

  void _showDepositActionSheet(
    DepositLedgerModel dep, {
    required bool isRefund,
  }) {
    final controller = NexusScope.read(context);
    final amount = roundUsd(
      isRefund ? dep.refundableAmount : dep.remainingToCollect,
    );
    showNexusBottomSheet<void>(
      context,
      title: isRefund ? 'Disburse Deposit Refund' : 'Collect Security Deposit',
      subtitle: 'Order ${dep.orderCode} · ${formatUsd(amount)}',
      child: _DepositActionSheet(
        orderCode: dep.orderCode,
        amount: amount,
        isRefund: isRefund,
        onCompleted: (method) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            '${isRefund ? 'Refunded' : 'Collected'} ${formatUsd(amount)} via ${friendlyMethodLabel(method)}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showStage2RefundSheet(
    OrderWorkflowModel wf,
    double refundableExtra,
  ) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Refund Post-Survey Extra Fee',
      subtitle: 'Order ${wf.code} · ${formatUsd(refundableExtra)}',
      child: _Stage2RefundSheet(
        orderCode: wf.code,
        amount: refundableExtra,
        onRefunded: (method) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            'Refunded ${formatUsd(refundableExtra)} extra fee via ${friendlyMethodLabel(method)}',
          );
          await _onMutated();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalHeld = _deposits.fold<double>(
      0,
      (sum, d) => sum + d.balanceHeld,
    );
    final refundQueueCount = _deposits
        .where((d) =>
            d.status == 'RefundPending' &&
            d.refundableAmount > 0 &&
            !d.needsReconciliation)
        .length;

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
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BentoMetricTile(
                    title: 'Refund Queue',
                    value:
                        '$refundQueueCount ${refundQueueCount == 1 ? 'order' : 'orders'}',
                    subtitle: 'Ready for payout disbursement',
                    accentColor: NexusColors.infoText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load deposit ledger',
              message: _error!,
              onRetry: _load,
            )
          else if (_deposits.isEmpty)
            const BentoEmptyCard(
              icon: CupertinoIcons.shield_lefthalf_fill,
              iconColor: NexusColors.neutralPurpleText,
              iconBackground: NexusColors.neutralPurpleBg,
              title: 'No deposit entries',
              subtitle: 'No deposit ledger entries recorded yet.',
            )
          else
            for (final dep in _deposits) ...[
              Builder(
                builder: (context) {
                  final canRefund = dep.status == 'RefundPending' &&
                      dep.refundableAmount > 0 &&
                      !dep.needsReconciliation;
                  final canCollectLegacy = dep.orderStatus == 'Feasible' &&
                      !dep.needsReconciliation &&
                      dep.remainingToCollect > 0;
                  final closedWf = _closedWorkflows[dep.orderCode];
                  final refundableExtra = closedWf == null
                      ? 0.0
                      : roundUsd(
                          (closedWf.additionalChargePaid -
                                  closedWf.additionalChargeRefunded)
                              .clamp(0.0, double.infinity),
                        );

                  return BentoCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BentoHeaderRow(
                          badges: [
                            ServiceTypeBadge(type: dep.type),
                            StatusPill.forStatus(
                              dep.needsReconciliation
                                  ? 'NeedsReconciliation'
                                  : dep.status,
                            ),
                            StatusPill.forOrderStatus(dep.orderStatus),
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
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: NexusColors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${dep.connectionCount}L',
                                    style: NexusTextStyles.monoCode(
                                      fontSize: 11.5,
                                      color: NexusColors.textSecondary,
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 10),
                        Text(dep.customerName,
                            style: NexusTextStyles.sectionTitle()),
                        const SizedBox(height: 4),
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
                              Expanded(
                                child: _LedgerCol(
                                    'Required', formatUsd(dep.requiredAmount)),
                              ),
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
                        if (dep.needsReconciliation) ...[
                          const SizedBox(height: 10),
                          _DepositGuidanceStrip(
                            text: 'Reconcile legacy deposit in Web Portal',
                            isWarning: true,
                          ),
                        ] else if (dep.orderStatus == 'Pending') ...[
                          const SizedBox(height: 10),
                          _DepositGuidanceStrip(
                            text: 'Submit Stage 1 deposit from Retail Orders',
                          ),
                        ] else if (dep.orderStatus ==
                            'PendingInitialBilling') ...[
                          const SizedBox(height: 10),
                          _DepositGuidanceStrip(
                            text: 'Awaiting Billing confirmation in Confirm tab',
                          ),
                        ] else if (canRefund || canCollectLegacy) ...[
                          const SizedBox(height: 12),
                          NexusPrimaryButton(
                            label: canRefund
                                ? 'Refund ${formatUsd(dep.refundableAmount)}'
                                : 'Collect ${formatUsd(dep.remainingToCollect)}',
                            compact: true,
                            color: canRefund
                                ? NexusColors.infoText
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
                            foregroundColor: NexusColors.infoText,
                            icon: CupertinoIcons.arrow_uturn_left_circle_fill,
                            onPressed: () => _showStage2RefundSheet(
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
    required this.amount,
    required this.isRefund,
    required this.onCompleted,
  });

  final String orderCode;
  final double amount;
  final bool isRefund;
  final Future<void> Function(String method) onCompleted;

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
  late final TextEditingController _refCtrl;
  late final TextEditingController _noteCtrl;
  late final String _operationId;

  String _method = 'BankTransfer';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _operationId = generateOperationId(widget.isRefund ? 'DEPREF' : 'DEPCOL');
    _refCtrl = TextEditingController(
      text: widget.isRefund
          ? 'REFUND-${widget.orderCode}'
          : 'DEP-${widget.orderCode}',
    );
    _noteCtrl = TextEditingController(
      text: widget.isRefund
          ? 'Disbursed deposit refund upon closure'
          : 'Collected security deposit at Billing Office',
    );
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      if (widget.isRefund) {
        await repo.refundDeposit(
          widget.orderCode,
          amount: widget.amount,
          method: _method,
          reference: _refCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          operationId: _operationId,
        );
      } else {
        await repo.collectDeposit(
          widget.orderCode,
          amount: widget.amount,
          method: _method,
          reference: _refCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          operationId: _operationId,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCompleted(_method);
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
    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                          selectedColor: NexusColors.neutralPurpleBg,
                          side: BorderSide(
                            color: _method == m.$1
                                ? NexusColors.billingAccent
                                    .withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _method == m.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _method == m.$1
                                ? NexusColors.billingAccent
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) => setState(() => _method = m.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference Code', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    decoration: InputDecoration(
                      hintText: widget.isRefund
                          ? 'REFUND-${widget.orderCode}'
                          : 'DEP-${widget.orderCode}',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Reference code is required'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Text('Voucher Note', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      hintText: 'Enter ledger voucher note',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Voucher note is required'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : widget.isRefund
                      ? 'Confirm Refund ${formatUsd(widget.amount)}'
                      : 'Confirm Collection ${formatUsd(widget.amount)}',
              color: widget.isRefund
                  ? NexusColors.infoText
                  : NexusColors.billingAccent,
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
    required this.amount,
    required this.onRefunded,
  });

  final String orderCode;
  final double amount;
  final Future<void> Function(String method) onRefunded;

  @override
  State<_Stage2RefundSheet> createState() => _Stage2RefundSheetState();
}

class _Stage2RefundSheetState extends State<_Stage2RefundSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  final _noteCtrl = TextEditingController(
      text: 'Refund post-survey extra charge on cancelled order');
  final String _operationId = generateOperationId('RF2');

  String _method = 'BankTransfer';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _refCtrl = TextEditingController(text: 'RF2-${widget.orderCode}');
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.refundFinalPayment(
        widget.orderCode,
        amount: widget.amount,
        method: _method,
        reference: _refCtrl.text.trim(),
        note: _noteCtrl.text.trim(),
        operationId: _operationId,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onRefunded(_method);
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
    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                          selectedColor: NexusColors.neutralPurpleBg,
                          side: BorderSide(
                            color: _method == m.$1
                                ? NexusColors.billingAccent
                                    .withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _method == m.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _method == m.$1
                                ? NexusColors.billingAccent
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) => setState(() => _method = m.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference Code', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    decoration: InputDecoration(
                      hintText: 'RF2-${widget.orderCode}',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Reference code is required'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Text('Voucher Note', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      hintText: 'Enter refund voucher note',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Voucher note is required'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Refunding...'
                  : 'Confirm Refund ${formatUsd(widget.amount)}',
              color: NexusColors.infoText,
              icon: CupertinoIcons.arrow_uturn_left_circle_fill,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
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
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: NexusTextStyles.monoCode(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DepositGuidanceStrip extends StatelessWidget {
  const _DepositGuidanceStrip({
    required this.text,
    this.isWarning = false,
  });

  final String text;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final fg = isWarning ? NexusColors.warningText : NexusColors.textSecondary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isWarning ? NexusColors.warningBg : NexusColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isWarning
              ? NexusColors.warningText.withValues(alpha: 0.24)
              : NexusColors.borderSubtle,
          width: 0.75,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              isWarning
                  ? CupertinoIcons.exclamationmark_triangle_fill
                  : CupertinoIcons.info_circle,
              size: 14,
              color: fg,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: NexusTextStyles.caption(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
