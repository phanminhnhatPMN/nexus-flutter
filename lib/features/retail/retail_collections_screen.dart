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
import 'package:app_nexus_service/features/shared/billing_sheets.dart';

/// Retail Collections screen for Store Bills & Read-Only Security Deposits status.
class RetailCollectionsScreen extends StatefulWidget {
  const RetailCollectionsScreen({super.key});

  @override
  State<RetailCollectionsScreen> createState() =>
      _RetailCollectionsScreenState();
}

class _RetailCollectionsScreenState extends State<RetailCollectionsScreen> {
  String _tab = 'bills';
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

  @override
  Widget build(BuildContext context) {
    final openBilling = _accounts.where((a) => a.isPayable).toList();
    final depositDisplayList = _deposits.where((d) {
      final isClosed = d.orderStatus == 'Cancelled' ||
          d.orderStatus == 'NotFeasible' ||
          d.connectionStatus == 'PermanentlyInactive' ||
          d.status == 'RefundPending' ||
          d.status == 'Refunded' ||
          d.status == 'Closed';
      if (isClosed) return false;
      if (d.needsReconciliation) return true;
      return d.orderStatus == 'Pending' ||
          d.orderStatus == 'PendingInitialBilling' ||
          (d.orderStatus == 'Feasible' && d.remainingToCollect > 0);
    }).toList();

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
                ? 'Store Bills (${openBilling.length})'
                : 'Deposits (${depositDisplayList.length})',
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load collections',
              message: _error!,
              onRetry: _load,
            )
          else if (_tab == 'bills') ...[
            if (openBilling.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.checkmark_seal_fill,
                iconColor: NexusColors.successText,
                iconBackground: NexusColors.successBg,
                title: 'All store bills settled',
                subtitle: 'No open retail billing accounts right now.',
              )
            else
              for (final account in openBilling) ...[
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
                        ],
                        trailing: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Due',
                              style: NexusTextStyles.caption(
                                color: NexusColors.textTertiary,
                              ).copyWith(fontSize: 11),
                            ),
                            Text(
                              formatUsd(account.currentDue),
                              style: NexusTextStyles.metricHero(
                                fontSize: 20,
                                color: NexusColors.dangerText,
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
                  ),
                ),
                const SizedBox(height: 12),
              ],
          ] else ...[
            if (depositDisplayList.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.shield,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No deposits awaiting action',
                subtitle: 'Open security deposits will appear here.',
              )
            else
              for (final dep in depositDisplayList) ...[
                _DepositReadOnlyCard(dep: dep),
                const SizedBox(height: 12),
              ],
          ],
        ],
      ),
    );
  }
}

class _DepositReadOnlyCard extends StatelessWidget {
  const _DepositReadOnlyCard({required this.dep});

  final DepositLedgerModel dep;

  @override
  Widget build(BuildContext context) {
    final String note;
    final Color noteColor;
    if (dep.needsReconciliation) {
      note = 'Requires review in Web Portal';
      noteColor = NexusColors.warningText;
    } else if (dep.orderStatus == 'Pending') {
      note = 'Submit security deposit from Retail Orders';
      noteColor = NexusColors.textSecondary;
    } else if (dep.orderStatus == 'PendingInitialBilling') {
      note = 'Waiting for Billing confirmation in Confirm tab';
      noteColor = NexusColors.textSecondary;
    } else if (dep.orderStatus == 'Feasible' && dep.remainingToCollect > 0) {
      note = 'Billing records security deposit receipts and refunds';
      noteColor = NexusColors.textSecondary;
    } else {
      note = 'No deposit action needed';
      noteColor = NexusColors.textSecondary;
    }

    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: dep.type),
              StatusPill.forStatus(
                dep.needsReconciliation ? 'NeedsReconciliation' : dep.status,
              ),
            ],
            trailing: Text(
              formatUsd(dep.remainingToCollect),
              style: NexusTextStyles.metricHero(
                fontSize: 20,
                color: dep.remainingToCollect > 0
                    ? NexusColors.retailAccentText
                    : NexusColors.successText,
              ),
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
              color: dep.needsReconciliation
                  ? NexusColors.warningBg
                  : NexusColors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: dep.needsReconciliation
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
                    dep.needsReconciliation
                        ? CupertinoIcons.exclamationmark_triangle_fill
                        : CupertinoIcons.info_circle,
                    size: 14,
                    color: noteColor,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    note,
                    style: NexusTextStyles.caption(color: noteColor),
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
