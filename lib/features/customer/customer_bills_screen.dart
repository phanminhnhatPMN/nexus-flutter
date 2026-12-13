import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/billing_sheets.dart';

/// Customer Bills & Online Payment screen.
class CustomerBillsScreen extends StatefulWidget {
  const CustomerBillsScreen({super.key});

  @override
  State<CustomerBillsScreen> createState() => _CustomerBillsScreenState();
}

class _CustomerBillsScreenState extends State<CustomerBillsScreen> {
  List<BillingAccountModel> _accounts = const [];
  bool _loading = false;
  String? _error;

  int? _lastDataVersion;
  String? _lastUsername;
  bool? _lastAuth;
  NexusRole? _lastRole;
  int _loadSeq = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final changed = _lastDataVersion != controller.dataVersion ||
        _lastUsername != controller.session.username ||
        _lastAuth != controller.isAuthenticated ||
        _lastRole != controller.role;
    if (changed) {
      final userChanged = _lastUsername != controller.session.username;
      _lastDataVersion = controller.dataVersion;
      _lastUsername = controller.session.username;
      _lastAuth = controller.isAuthenticated;
      _lastRole = controller.role;
      Future.microtask(() {
        if (!mounted) return;
        _loadBilling(resetCache: userChanged);
      });
    }
  }

  Future<void> _loadBilling({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _accounts = const [];
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _accounts = const [];
      }
      _loading = true;
      _error = null;
    });
    try {
      final fetched = await controller.repository.listCustomerBilling();
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _accounts = fetched;
        _error = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = 'Unable to load customer bills.');
    } finally {
      if (mounted && seq == _loadSeq) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: NexusColors.customerAccent,
      onRefresh: _loadBilling,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Bills',
            subtitle: 'Monthly invoices & online payments',
            role: NexusRole.customer,
          ),
            if (_loading && _accounts.isEmpty) ...[
              const BentoLoadingCard(),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              BentoErrorCard(
                title: 'Could not load bills',
                message: _error!,
                onRetry: _loadBilling,
              ),
              const SizedBox(height: 12),
            ],
            if (_accounts.isEmpty && !_loading && _error == null)
              const BentoEmptyCard(
                icon: CupertinoIcons.doc_plaintext,
                iconColor: NexusColors.customerAccent,
                iconBackground: NexusColors.successBg,
                title: 'No billing accounts yet',
                subtitle:
                    'Invoices appear here once a service order is connected and billed.',
              )
            else
              for (final account in _accounts) ...[
                BentoCard(
                  onTap: () => showCurrentInvoiceSheet(
                    context,
                    account,
                    paymentChannel: 'CustomerPortal',
                    accentColor: NexusColors.customerAccent,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BentoHeaderRow(
                        badges: [
                          ServiceTypeBadge(type: account.type),
                          StatusPill.forStatus(account.invoiceStatus),
                          if (account.connectionStatus != 'Active')
                            StatusPill.forStatus(account.connectionStatus),
                        ],
                        trailing: const BentoChevronCircle(),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        account.planName,
                        style: NexusTextStyles.sectionTitle(),
                      ),
                      const SizedBox(height: 6),
                      CopyableCodeBadge(
                        rawCode: account.accountId,
                        displayCode: formatAccountId(account.accountId),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          NexusActivityRing(
                            progress: account.invoiceStatus == 'NotBilled'
                                ? 0.0
                                : account.paymentProgress,
                            color: account.invoiceStatus == 'NotBilled'
                                ? NexusColors.textTertiary
                                : (account.isPayable
                                    ? NexusColors.customerAccentBright
                                    : NexusColors.successText),
                            size: 74,
                            strokeWidth: 8,
                            centerIcon: account.invoiceStatus == 'NotBilled'
                                ? CupertinoIcons.clock
                                : null,
                            centerLabel: account.invoiceStatus == 'NotBilled'
                                ? null
                                : '${(account.paymentProgress * 100).round()}%',
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  account.invoiceStatus == 'NotBilled'
                                      ? 'Est. Cycle Rental'
                                      : 'Balance Due',
                                  style: NexusTextStyles.caption(),
                                ),
                                Text(
                                  formatUsd(account.currentDue),
                                  style: NexusTextStyles.metricHero(
                                    fontSize: 24,
                                    color: account.isPayable
                                        ? NexusColors.dangerText
                                        : (account.invoiceStatus == 'NotBilled'
                                            ? NexusColors.textSecondary
                                            : NexusColors.successText),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Total ${formatUsd(account.currentTotal)} · Paid ${formatUsd(account.currentPaid)}',
                                  style: NexusTextStyles.caption(),
                                ),
                                if (account.isPayable &&
                                    account.dueDate != null &&
                                    account.dueDate!.trim().isNotEmpty &&
                                    account.dueDate!.trim() != '—') ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Due ${formatLocalTimestamp(account.dueDate)}',
                                    style: NexusTextStyles.caption(
                                      color: NexusColors.dangerText,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: NexusColors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        CupertinoIcons.shield_lefthalf_fill,
                                        size: 13,
                                        color: NexusColors.publicAccent,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'Deposit Held: ${formatUsd(account.depositHeld)}',
                                          style: NexusTextStyles.caption(
                                            color: NexusColors.publicAccent,
                                          ).copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: NexusPrimaryButton(
                              label: account.isPayable
                                  ? 'Pay Now'
                                  : (account.invoiceStatus == 'NotBilled'
                                      ? 'Not Billed'
                                      : 'Paid in Full'),
                              compact: true,
                              color: NexusColors.customerAccent,
                              icon: account.isPayable
                                  ? CupertinoIcons.creditcard_fill
                                  : (account.invoiceStatus == 'NotBilled'
                                      ? CupertinoIcons.clock
                                      : CupertinoIcons.checkmark_seal_fill),
                              onPressed: account.isPayable
                                  ? () => showRecordPaymentSheet(
                                        context,
                                        account: account,
                                        channel: 'CustomerPortal',
                                        accentColor: NexusColors.customerAccent,
                                      )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: NexusSecondaryButton(
                              label: 'History (${account.payments.length})',
                              compact: true,
                              onPressed: () =>
                                  showAccountHistorySheet(context, account),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
        ],
      ),
    );
  }
}
