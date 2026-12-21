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
import 'package:app_nexus_service/features/shared/billing_sheets.dart';

/// Retail Collections screen for Store Bills & Read-Only Security Deposits status.
class RetailCollectionsScreen extends StatefulWidget {
  const RetailCollectionsScreen({super.key});

  @override
  State<RetailCollectionsScreen> createState() =>
      _RetailCollectionsScreenState();
}

class _RetailCollectionsScreenState extends State<RetailCollectionsScreen> {
  final _billSearchCtrl = TextEditingController();
  final _depositSearchCtrl = TextEditingController();

  String _tab = 'bills';
  String _billQuery = '';
  String _billStatusFilter = 'ALL'; // ALL | Unpaid | Paid | NotBilled
  String _depositQuery = '';
  String _depositFilter = 'open'; // open | all
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<BillingAccountModel> _accounts = const [];
  List<DepositLedgerModel> _deposits = const [];

  @override
  void dispose() {
    _billSearchCtrl.dispose();
    _depositSearchCtrl.dispose();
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

      if (!controller.isAuthenticated || controller.role != NexusRole.retail) {
        Future.microtask(() {
          if (!mounted) return;
          _loadSeq++;
          setState(() {
            _accounts = const [];
            _deposits = const [];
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
    if (!controller.isAuthenticated || controller.role != NexusRole.retail) {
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
      final results = await Future.wait([
        repo.listRetailBillingAccounts(),
        repo.listDeposits(),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _accounts = results[0] as List<BillingAccountModel>;
        _deposits = results[1] as List<DepositLedgerModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load collections. Please try again.';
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

  bool _isOpenDeposit(DepositLedgerModel d) {
    final isClosed = d.orderStatus == 'Cancelled' ||
        d.orderStatus == 'NotFeasible' ||
        d.connectionStatus == 'PermanentlyInactive' ||
        d.status == 'RefundPending' ||
        d.status == 'Refunded' ||
        d.status == 'Closed';
    if (isClosed) return false;
    return d.orderStatus == 'Pending' ||
        d.orderStatus == 'PendingInitialBilling' ||
        (d.orderStatus == 'Feasible' && d.remainingToCollect > 0);
  }

  void _showDepositDetailSheet(DepositLedgerModel dep) {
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
              iconColor: NexusColors.retailAccentText,
              iconBackground: NexusColors.warningBg,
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final billNeedle = _billQuery.trim().toLowerCase();
    final filteredBills = _accounts.where((a) {
      if (_billStatusFilter != 'ALL' && a.invoiceStatus != _billStatusFilter) {
        return false;
      }
      if (billNeedle.isEmpty) return true;
      return a.accountId.toLowerCase().contains(billNeedle) ||
          a.orderCode.toLowerCase().contains(billNeedle) ||
          a.customerName.toLowerCase().contains(billNeedle) ||
          a.customerCode.toLowerCase().contains(billNeedle) ||
          a.planName.toLowerCase().contains(billNeedle) ||
          a.cityCode.toLowerCase().contains(billNeedle) ||
          (a.latestInvoiceNumber?.toLowerCase().contains(billNeedle) ?? false);
    }).toList(growable: false);

    final openDepositsCount = _deposits.where(_isOpenDeposit).length;
    final depositNeedle = _depositQuery.trim().toLowerCase();
    final filteredDeposits = _deposits.where((d) {
      if (_depositFilter == 'open' && !_isOpenDeposit(d)) {
        return false;
      }
      if (depositNeedle.isEmpty) return true;
      return d.orderCode.toLowerCase().contains(depositNeedle) ||
          (d.accountId?.toLowerCase().contains(depositNeedle) ?? false) ||
          d.customerName.toLowerCase().contains(depositNeedle) ||
          d.status.toLowerCase().contains(depositNeedle) ||
          friendlyOrderStatusLabel(d.orderStatus)
              .toLowerCase()
              .contains(depositNeedle);
    }).toList(growable: false);

    final hasBillFilter =
        _billQuery.trim().isNotEmpty || _billStatusFilter != 'ALL';
    final hasDepositFilter =
        _depositQuery.trim().isNotEmpty || _depositFilter != 'open';

    return RefreshIndicator(
      color: NexusColors.retailAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Collections',
            subtitle: 'Store Bills & Security Deposits',
            role: NexusRole.retail,
          ),
          NexusSegmentedPill<String>(
            values: const ['bills', 'deposits'],
            selected: _tab,
            accentColor: NexusColors.retailAccentText,
            labelBuilder: (v) => v == 'bills'
                ? 'Store Bills (${_accounts.length})'
                : 'Deposits ($openDepositsCount)',
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 12),
          if (_tab == 'bills') ...[
            BentoCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: TextField(
                controller: _billSearchCtrl,
                maxLength: 120,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _billQuery = v),
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  hintText: 'Search account ID, order, or customer...',
                  prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                  suffixIcon: _billQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            size: 18,
                          ),
                          onPressed: () {
                            _billSearchCtrl.clear();
                            setState(() => _billQuery = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in const [
                    ('ALL', 'All'),
                    ('Unpaid', 'Unpaid'),
                    ('Paid', 'Paid'),
                    ('NotBilled', 'Not Billed'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(chip.$2),
                      selected: _billStatusFilter == chip.$1,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: NexusColors.warningBg,
                      side: BorderSide(
                        color: _billStatusFilter == chip.$1
                            ? NexusColors.retailAccentText
                                .withValues(alpha: 0.45)
                            : NexusColors.borderSubtle,
                        width: _billStatusFilter == chip.$1 ? 1.2 : 0.8,
                      ),
                      labelStyle: NexusTextStyles.caption(
                        color: _billStatusFilter == chip.$1
                            ? NexusColors.retailAccentText
                            : NexusColors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _billStatusFilter = chip.$1);
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            BentoCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: TextField(
                controller: _depositSearchCtrl,
                maxLength: 120,
                textInputAction: TextInputAction.search,
                onChanged: (v) {
                  setState(() {
                    if (v.trim().isNotEmpty &&
                        _depositQuery.trim().isEmpty &&
                        _depositFilter == 'open') {
                      _depositFilter = 'all';
                    }
                    _depositQuery = v;
                  });
                },
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  hintText: 'Search order ID, account, or customer...',
                  prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                  suffixIcon: _depositQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            size: 18,
                          ),
                          onPressed: () {
                            _depositSearchCtrl.clear();
                            setState(() => _depositQuery = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in [
                    ('open', 'Open ($openDepositsCount)'),
                    ('all', 'All (${_deposits.length})'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(chip.$2),
                      selected: _depositFilter == chip.$1,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: NexusColors.warningBg,
                      side: BorderSide(
                        color: _depositFilter == chip.$1
                            ? NexusColors.retailAccentText
                                .withValues(alpha: 0.45)
                            : NexusColors.borderSubtle,
                        width: _depositFilter == chip.$1 ? 1.2 : 0.8,
                      ),
                      labelStyle: NexusTextStyles.caption(
                        color: _depositFilter == chip.$1
                            ? NexusColors.retailAccentText
                            : NexusColors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _depositFilter = chip.$1);
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load collections',
              message: _error!,
              onRetry: _load,
            )
          else if (_tab == 'bills') ...[
            if (filteredBills.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.checkmark_seal_fill,
                iconColor: NexusColors.successText,
                iconBackground: NexusColors.successBg,
                title: _accounts.isEmpty
                    ? 'No store billing accounts'
                    : 'No matching store bills',
                subtitle: _accounts.isEmpty
                    ? 'Connected retail billing accounts will appear here.'
                    : 'Try clearing the search query or status filter.',
                action: hasBillFilter
                    ? NexusSecondaryButton(
                        label: 'Reset Filters',
                        compact: true,
                        onPressed: () {
                          _billSearchCtrl.clear();
                          setState(() {
                            _billQuery = '';
                            _billStatusFilter = 'ALL';
                          });
                        },
                      )
                    : null,
              )
            else
              for (final account in filteredBills) ...[
                BentoCard(
                  onTap: () => showCurrentInvoiceSheet(
                    context,
                    account,
                    paymentChannel: 'RetailOutlet',
                    accentColor: NexusColors.retailAccent,
                    onPaymentSuccess: _onMutated,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BentoHeaderRow(
                        badges: [
                          ServiceTypeBadge(type: account.type),
                          StatusPill.forStatus(account.invoiceStatus),
                          if (account.isOverdue)
                            StatusPill.forStatus('Overdue'),
                          if (account.connectionStatus != 'Active')
                            StatusPill.forStatus(account.connectionStatus),
                        ],
                        trailing: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              account.currentDue > 0
                                  ? 'Due'
                                  : account.invoiceStatus == 'Paid'
                                      ? 'Paid'
                                      : 'Balance',
                              style: NexusTextStyles.caption(
                                color: NexusColors.textTertiary,
                              ).copyWith(fontSize: 11),
                            ),
                            Text(
                              account.currentDue > 0
                                  ? formatUsd(account.currentDue)
                                  : account.invoiceStatus == 'Paid'
                                      ? formatUsd(account.currentTotal)
                                      : formatUsd(0),
                              style: NexusTextStyles.metricHero(
                                fontSize: 20,
                                color: account.currentDue > 0
                                    ? NexusColors.dangerText
                                    : account.invoiceStatus == 'Paid'
                                        ? NexusColors.successText
                                        : NexusColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(account.customerName,
                          style: NexusTextStyles.sectionTitle()),
                      const SizedBox(height: 2),
                      Text(
                        '${account.planName} · ${formatLineCount(account.connectionCount)}',
                        style: NexusTextStyles.caption(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      CopyableCodeBadge(
                        rawCode: account.accountId,
                        displayCode: formatAccountId(account.accountId),
                      ),
                      if (account.isPayable) ...[
                        const SizedBox(height: 12),
                        NexusPrimaryButton(
                          label: 'Collect Payment',
                          compact: true,
                          color: NexusColors.retailAccent,
                          icon: CupertinoIcons.money_dollar_circle_fill,
                          onPressed: () => showRecordPaymentSheet(
                            context,
                            account: account,
                            channel: 'RetailOutlet',
                            accentColor: NexusColors.retailAccent,
                            onSuccess: _onMutated,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
          ] else ...[
            if (filteredDeposits.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.shield,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: _depositFilter == 'open' && _depositQuery.trim().isEmpty
                    ? 'No deposits awaiting action'
                    : 'No matching deposits',
                subtitle:
                    _depositFilter == 'open' && _depositQuery.trim().isEmpty
                        ? 'Open security deposits will appear here.'
                        : 'Try clearing search or viewing all deposits.',
                action: hasDepositFilter ||
                        (_depositFilter == 'open' && _deposits.isNotEmpty)
                    ? NexusSecondaryButton(
                        label: _depositFilter == 'open' &&
                                _depositQuery.trim().isEmpty
                            ? 'Show All (${_deposits.length})'
                            : 'Reset Filters',
                        compact: true,
                        onPressed: () {
                          _depositSearchCtrl.clear();
                          setState(() {
                            _depositQuery = '';
                            _depositFilter = 'all';
                          });
                        },
                      )
                    : null,
              )
            else
              for (final dep in filteredDeposits) ...[
                _DepositReadOnlyCard(
                  dep: dep,
                  onTap: () => _showDepositDetailSheet(dep),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ],
      ),
    );
  }
}

class _DepositReadOnlyCard extends StatelessWidget {
  const _DepositReadOnlyCard({
    required this.dep,
    required this.onTap,
  });

  final DepositLedgerModel dep;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String note;
    if (dep.orderStatus == 'Pending') {
      note = 'Submit security deposit from Retail Orders';
    } else if (dep.orderStatus == 'PendingInitialBilling') {
      note = 'Waiting for Billing confirmation';
    } else if (dep.orderStatus == 'Feasible' && dep.remainingToCollect > 0) {
      note = 'Billing records security deposit receipts and refunds';
    } else if (dep.status == 'RefundPending') {
      note = 'Refund pending with Billing';
    } else if (dep.status == 'Refunded') {
      note = 'Deposit refunded by Billing';
    } else if (dep.status == 'Waived') {
      note = 'Deposit waived (100% bulk discount)';
    } else if (dep.status == 'Collected') {
      note = 'Deposit verified and held';
    } else if (dep.status == 'Closed') {
      note = 'Closed with no held deposit';
    } else {
      note = 'No deposit action needed';
    }

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: dep.type),
              StatusPill.forStatus(dep.status),
            ],
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dep.remainingToCollect > 0
                      ? formatUsd(dep.remainingToCollect)
                      : formatUsd(dep.balanceHeld),
                  style: NexusTextStyles.metricHero(
                    fontSize: 19,
                    color: dep.remainingToCollect > 0
                        ? NexusColors.retailAccentText
                        : NexusColors.successText,
                  ),
                ),
                const SizedBox(width: 6),
                const BentoChevronCircle(),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(dep.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            'Order ${dep.orderCode} (${friendlyOrderStatusLabel(dep.orderStatus)}) · ${formatLineCount(dep.connectionCount)} · ${dep.bulkDiscountPercent}% waiver',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 10),
          Container(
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
                    note,
                    style: NexusTextStyles.caption(
                      color: NexusColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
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
