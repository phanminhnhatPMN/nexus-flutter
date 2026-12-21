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

enum _CustomerBillFilter { all, unpaid, paid, notBilled }

/// Customer Bills & Online Payment screen with compact Balance Summary hero,
/// priority-sorted bill cards, and a clean muted section for Closed accounts.
class CustomerBillsScreen extends StatefulWidget {
  const CustomerBillsScreen({super.key});

  @override
  State<CustomerBillsScreen> createState() => _CustomerBillsScreenState();
}

class _CustomerBillsScreenState extends State<CustomerBillsScreen> {
  List<BillingAccountModel> _accounts = const [];
  _CustomerBillFilter _statusFilter = _CustomerBillFilter.all;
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
        _statusFilter = _CustomerBillFilter.all;
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _accounts = const [];
        _statusFilter = _CustomerBillFilter.all;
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

  IconData _serviceIcon(ServiceType type) => switch (type) {
        ServiceType.broadband => CupertinoIcons.wifi,
        ServiceType.dialUp => CupertinoIcons.globe,
        ServiceType.landline => CupertinoIcons.phone_fill,
      };

  Color _serviceAccent(ServiceType type) => switch (type) {
        ServiceType.broadband => NexusColors.publicAccent,
        ServiceType.dialUp => NexusColors.adminAccent,
        ServiceType.landline => NexusColors.customerAccent,
      };

  bool _isClosedSettled(BillingAccountModel account) =>
      account.connectionStatus == 'PermanentlyInactive' && !account.isPayable;

  int _sortPriority(BillingAccountModel account) {
    if (account.isPayable) {
      return account.invoiceStatus == 'Overdue' ? 0 : 1;
    }
    if (account.connectionStatus == 'Active') {
      return account.invoiceStatus == 'NotBilled' ? 3 : 2;
    }
    if (account.connectionStatus == 'TemporarilyInactive') return 4;
    return 5;
  }

  Widget _buildBalanceSummaryHero() {
    final payableAccounts = _accounts.where((a) => a.isPayable).toList();
    final totalDue =
        payableAccounts.fold<double>(0.0, (sum, a) => sum + a.currentDue);
    final hasBalanceDue = totalDue > 0;
    final activeCount =
        _accounts.where((a) => a.connectionStatus == 'Active').length;
    final earliestDueDate = payableAccounts
        .map((a) => a.dueDate?.trim())
        .where((d) => d != null && d.isNotEmpty && d != '—')
        .firstOrNull;

    final accent =
        hasBalanceDue ? NexusColors.dangerText : NexusColors.successText;
    final iconBg =
        hasBalanceDue ? NexusColors.dangerBg : NexusColors.successBg;
    final gradientColors = hasBalanceDue
        ? const [Color(0xFFFFF6F5), Color(0xFFFFFFFF)]
        : const [Color(0xFFF3FCF6), Color(0xFFFFFFFF)];

    return BentoCard(
      padding: const EdgeInsets.all(15),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors,
      ),
      borderColor: accent.withValues(alpha: 0.18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              hasBalanceDue
                  ? CupertinoIcons.creditcard_fill
                  : CupertinoIcons.checkmark_seal_fill,
              size: 22,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasBalanceDue ? 'Total Balance Due' : 'All Bills Settled',
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatUsd(totalDue),
                      style: NexusTextStyles.metricHero(
                        fontSize: 19,
                        color: accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  hasBalanceDue
                      ? [
                          '${payableAccounts.length} unpaid ${payableAccounts.length == 1 ? 'bill' : 'bills'}',
                          if (earliestDueDate != null)
                            'Due ${formatShortDate(earliestDueDate)}'
                          else
                            'Full balance via PayPal',
                        ].join(' · ')
                      : (activeCount > 0
                          ? '$activeCount active ${activeCount == 1 ? 'line' : 'lines'} in good standing'
                          : 'No unpaid invoices'),
                  style: NexusTextStyles.caption(
                    color: hasBalanceDue
                        ? NexusColors.dangerText
                        : NexusColors.textSecondary,
                  ).copyWith(
                    fontWeight:
                        hasBalanceDue ? FontWeight.w600 : FontWeight.w400,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _primaryPillStatus(BillingAccountModel account) {
    if (_isClosedSettled(account)) return 'PermanentlyInactive';
    if (account.isPayable) return account.invoiceStatus;
    if (account.connectionStatus == 'TemporarilyInactive') {
      return 'TemporarilyInactive';
    }
    return account.invoiceStatus;
  }

  String? _refundFooterText(BillingAccountModel account) {
    final normalized = account.refundStatus.trim();
    if (normalized == 'Pending' || normalized == 'RefundPending') {
      return account.depositHeld > 0
          ? 'Deposit refund pending · ${formatUsd(account.depositHeld)}'
          : 'Deposit refund pending';
    }
    if (normalized == 'Refunded') {
      return 'Security deposit refunded';
    }
    return null;
  }

  bool _matchesStatusFilter(BillingAccountModel account) =>
      switch (_statusFilter) {
        _CustomerBillFilter.all => true,
        _CustomerBillFilter.unpaid =>
          account.isPayable ||
              account.invoiceStatus == 'Unpaid' ||
              account.invoiceStatus == 'Overdue',
        _CustomerBillFilter.paid => account.invoiceStatus == 'Paid',
        _CustomerBillFilter.notBilled => account.invoiceStatus == 'NotBilled',
      };

  String _filterLabel(_CustomerBillFilter filter) => switch (filter) {
        _CustomerBillFilter.all => 'All',
        _CustomerBillFilter.unpaid => 'Unpaid',
        _CustomerBillFilter.paid => 'Paid',
        _CustomerBillFilter.notBilled => 'Not Billed',
      };

  (Color fg, Color bg) _filterPalette(_CustomerBillFilter filter) =>
      switch (filter) {
        _CustomerBillFilter.all => (
            NexusColors.readableAccent(NexusColors.customerAccent),
            NexusColors.successBg,
          ),
        _CustomerBillFilter.unpaid => (
            NexusColors.warningText,
            NexusColors.warningBg,
          ),
        _CustomerBillFilter.paid => (
            NexusColors.successText,
            NexusColors.successBg,
          ),
        _CustomerBillFilter.notBilled => (
            NexusColors.neutralGrayText,
            NexusColors.neutralGrayBg,
          ),
      };

  Widget _buildStatusFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var i = 0; i < _CustomerBillFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final filter = _CustomerBillFilter.values[i];
                final selected = _statusFilter == filter;
                final (fg, bg) = _filterPalette(filter);
                return Material(
                  color: selected ? bg : NexusColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!selected) {
                        HapticFeedback.selectionClick();
                        setState(() => _statusFilter = filter);
                      }
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: selected
                              ? fg.withValues(alpha: 0.28)
                              : NexusColors.borderSubtle,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        _filterLabel(filter),
                        style: NexusTextStyles.caption(
                          color: selected ? fg : NexusColors.textSecondary,
                        ).copyWith(
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBillCard(
    BuildContext context,
    BillingAccountModel account, {
    bool isClosedSection = false,
    bool isSuspended = false,
  }) {
    final accent = isClosedSection
        ? NexusColors.textSecondary
        : _serviceAccent(account.type);
    final isNotBilled = account.invoiceStatus == 'NotBilled';
    final hasDueDate = account.isPayable &&
        account.dueDate != null &&
        account.dueDate!.trim().isNotEmpty &&
        account.dueDate!.trim() != '—';
    final dueDateLabel = hasDueDate ? formatShortDate(account.dueDate) : null;
    final lastPaidRaw = account.lastPaymentTimestamp;
    final lastPaidLabel =
        lastPaidRaw != null ? formatShortDate(lastPaidRaw) : null;
    final nextCycleRaw = (!isClosedSection &&
            account.connectionStatus == 'Active' &&
            !account.isPayable)
        ? account.nextBillingCycleIso
        : null;
    final nextCycleLabel =
        nextCycleRaw != null ? formatShortDate(nextCycleRaw) : null;
    final refundNote = isClosedSection ? _refundFooterText(account) : null;
    final hasHistory = account.payments.isNotEmpty;
    final showFooter = account.isPayable || hasHistory || refundNote != null;

    // Never display estimated cycle rental as an owed amount on closed/unbilled lines.
    final displayAmount = account.isPayable ? account.currentDue : 0.0;
    final amountColor = account.isPayable
        ? NexusColors.dangerText
        : ((isClosedSection || isNotBilled)
            ? NexusColors.textSecondary
            : NexusColors.successText);

    final String summaryLine;
    if (account.isPayable) {
      summaryLine = dueDateLabel != null
          ? 'Due $dueDateLabel · PayPal full balance'
          : 'Full balance payment via PayPal';
    } else if (isClosedSection) {
      summaryLine = isNotBilled
          ? 'Service terminated · No balance due'
          : (lastPaidLabel != null
              ? 'Paid $lastPaidLabel · Service terminated'
              : 'Service terminated · Paid ${formatUsd(account.currentTotal)}');
    } else if (isNotBilled) {
      summaryLine = account.currentDue > 0
          ? 'No invoice yet · Est. ${formatUsd(account.currentDue)}/cycle'
          : 'No invoice issued yet';
    } else {
      summaryLine = lastPaidLabel != null
          ? 'Total ${formatUsd(account.currentTotal)} · Paid $lastPaidLabel'
          : 'Total ${formatUsd(account.currentTotal)} · Paid in full';
    }

    final String? scheduleLine;
    if (account.isPayable && account.invoices.isNotEmpty) {
      scheduleLine = 'Billing period: ${account.invoices.first.periodLabel}';
    } else if (nextCycleLabel != null && nextCycleLabel != '—') {
      scheduleLine = 'Next billing cycle: $nextCycleLabel';
    } else {
      scheduleLine = null;
    }

    final accountSubtitle = (account.isPayable &&
            account.connectionStatus != 'Active')
        ? '${formatAccountId(account.accountId)} · ${account.connectionStatus == 'TemporarilyInactive' ? 'Suspended' : 'Terminated'}'
        : formatAccountId(account.accountId);

    return BentoCard(
      padding: const EdgeInsets.all(14),
      backgroundColor: isClosedSection
          ? NexusColors.surface.withValues(alpha: 0.88)
          : NexusColors.surface,
      onTap: () => showCurrentInvoiceSheet(
        context,
        account,
        paymentChannel: isSuspended ? null : 'CustomerPortal',
        accentColor: NexusColors.customerAccent,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Compact Header (unified with My Orders)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isClosedSection ? 0.10 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _serviceIcon(account.type),
                  size: 19,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            account.planName,
                            style: NexusTextStyles.cardTitle(
                              color: isClosedSection
                                  ? NexusColors.textSecondary
                                  : NexusColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill.forStatus(_primaryPillStatus(account)),
                        const SizedBox(width: 6),
                        const BentoChevronCircle(size: 24),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      accountSubtitle,
                      style: NexusTextStyles.monoCode(
                        fontSize: 12,
                        color: NexusColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Clean Balance Summary Strip
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summaryLine,
                      style: NexusTextStyles.caption(
                        color: account.isPayable
                            ? NexusColors.dangerText
                            : NexusColors.textSecondary,
                      ).copyWith(
                        fontWeight: account.isPayable
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (scheduleLine != null) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.calendar,
                            size: 12,
                            color: NexusColors.textTertiary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              scheduleLine,
                              style: NexusTextStyles.caption(
                                color: NexusColors.textTertiary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatUsd(displayAmount),
                style: NexusTextStyles.monoCode(
                  fontSize: account.isPayable ? 18 : 16,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
            ],
          ),

          // 3. Action / Receipt Footer (only real actions; no dead disabled buttons)
          if (showFooter) ...[
            const Divider(height: 18),
            if (account.isPayable)
              Row(
                children: [
                  Expanded(
                    child: NexusPrimaryButton(
                      label: 'Pay with PayPal',
                      compact: true,
                      color: NexusColors.customerAccent,
                      icon: CupertinoIcons.creditcard_fill,
                      onPressed: isSuspended
                          ? null
                          : () => showRecordPaymentSheet(
                                context,
                                account: account,
                                channel: 'CustomerPortal',
                                accentColor: NexusColors.customerAccent,
                              ),
                    ),
                  ),
                  if (hasHistory) ...[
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
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      refundNote ??
                          '${account.invoices.length} ${account.invoices.length == 1 ? 'invoice' : 'invoices'} · Tap card for details',
                      style: NexusTextStyles.caption(
                        color: refundNote != null
                            ? (account.refundStatus == 'Refunded'
                                ? NexusColors.successText
                                : NexusColors.warningText)
                            : NexusColors.textSecondary,
                      ).copyWith(
                        fontWeight: refundNote != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hasHistory) ...[
                    const SizedBox(width: 8),
                    Material(
                      color: NexusColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showAccountHistorySheet(context, account),
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5.5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                CupertinoIcons.clock,
                                size: 13,
                                color: NexusColors.textPrimary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'History (${account.payments.length})',
                                style: NexusTextStyles.caption(
                                  color: NexusColors.textPrimary,
                                ).copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final isSuspended = controller.isCustomerSuspended;
    final filteredAccounts = _accounts.where(_matchesStatusFilter).toList();
    final primaryAccounts = filteredAccounts
        .where((a) => !_isClosedSettled(a))
        .toList()
      ..sort((a, b) {
        final prio = _sortPriority(a).compareTo(_sortPriority(b));
        if (prio != 0) return prio;
        return b.currentDue.compareTo(a.currentDue);
      });
    final closedAccounts = filteredAccounts.where(_isClosedSettled).toList();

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
          if (isSuspended) ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.warningBg,
              borderColor: NexusColors.warningText.withValues(alpha: 0.28),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      CupertinoIcons.exclamationmark_triangle_fill,
                      size: 18,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Account Suspended',
                          style: NexusTextStyles.cardTitle(
                            color: NexusColors.warningText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Your subscriber account is suspended in read-only mode. Online PayPal payments are disabled until an administrator reactivates your account.',
                          style: NexusTextStyles.caption(
                            color: NexusColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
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
          else if (_accounts.isNotEmpty) ...[
            _buildBalanceSummaryHero(),
            const SizedBox(height: 10),
            _buildStatusFilterBar(),
            const SizedBox(height: 14),
            if (primaryAccounts.isEmpty && closedAccounts.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.doc_plaintext,
                iconColor: NexusColors.customerAccent,
                iconBackground: NexusColors.successBg,
                title: 'No matching bills',
                subtitle:
                    'No billing accounts match the "${_filterLabel(_statusFilter)}" filter.',
                action: NexusSecondaryButton(
                  label: 'Show All',
                  compact: true,
                  onPressed: () =>
                      setState(() => _statusFilter = _CustomerBillFilter.all),
                ),
              )
            else ...[
              for (final account in primaryAccounts) ...[
                _buildBillCard(
                  context,
                  account,
                  isSuspended: isSuspended,
                ),
                const SizedBox(height: 10),
              ],
              if (closedAccounts.isNotEmpty) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'CLOSED ACCOUNTS',
                          style: NexusTextStyles.eyebrow(),
                        ),
                      ),
                      Text(
                        '${closedAccounts.length}',
                        style: NexusTextStyles.monoCode(
                          fontSize: 12,
                          color: NexusColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final account in closedAccounts) ...[
                  _buildBillCard(
                    context,
                    account,
                    isClosedSection: true,
                    isSuspended: isSuspended,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ],
        ],
      ),
    );
  }
}
