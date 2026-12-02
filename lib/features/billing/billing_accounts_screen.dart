import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/billing_sheets.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Billing Department Accounts, Cycle Invoice Generator (12.24% tax), & CityOffice Payments.
class BillingAccountsScreen extends StatefulWidget {
  const BillingAccountsScreen({super.key});

  @override
  State<BillingAccountsScreen> createState() => _BillingAccountsScreenState();
}

class _BillingAccountsScreenState extends State<BillingAccountsScreen> {
  String _statusFilter = 'ALL';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final accounts = NexusMockData.billingAccounts.where((a) {
      final matchesStatus =
          _statusFilter == 'ALL' || a.invoiceStatus == _statusFilter;
      final q = _query.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          a.accountId.toLowerCase().contains(q) ||
          a.customerName.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Billing',
          subtitle: 'Cycle Invoices & Payments',
          role: NexusRole.billing,
        ),
        BentoCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              fillColor: Colors.transparent,
              hintText: 'Search 16-char Account ID or customer...',
              prefixIcon: Icon(CupertinoIcons.search, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 10),
        NexusSegmentedPill<String>(
          values: const ['ALL', 'Unpaid', 'PartiallyPaid', 'Paid'],
          selected: _statusFilter,
          accentColor: NexusColors.billingAccent,
          labelBuilder: (s) => s == 'PartiallyPaid'
              ? 'Partial'
              : s == 'ALL'
                  ? 'All'
                  : s,
          onChanged: (s) => setState(() => _statusFilter = s),
        ),
        const SizedBox(height: 14),
        for (final acc in accounts) ...[
          BentoCard(
            onTap: () => showAccountInvoicesSheet(context, acc),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: acc.type),
                    StatusPill.forStatus(acc.invoiceStatus),
                  ],
                  trailing: const BentoChevronCircle(),
                ),
                const SizedBox(height: 10),
                Text(acc.customerName, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 4),
                CopyableCodeBadge(
                  rawCode: acc.accountId,
                  displayCode: formatAccountId(acc.accountId),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    NexusActivityRing(
                      progress: acc.paymentProgress,
                      color: acc.currentDue > 0
                          ? NexusColors.billingAccent
                          : NexusColors.successText,
                      size: 68,
                      strokeWidth: 8,
                      centerLabel: '${(acc.paymentProgress * 100).round()}%',
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: _MiniAmountCol(
                              label: 'Total',
                              value: formatUsd(acc.currentTotal),
                            ),
                          ),
                          Expanded(
                            child: _MiniAmountCol(
                              label: 'Paid',
                              value: formatUsd(acc.currentPaid),
                              color: NexusColors.successText,
                            ),
                          ),
                          Expanded(
                            child: _MiniAmountCol(
                              label: 'Due',
                              value: formatUsd(acc.currentDue),
                              color: acc.currentDue > 0
                                  ? NexusColors.dangerText
                                  : NexusColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: NexusPrimaryButton(
                        label: 'Record Payment',
                        compact: true,
                        color: NexusColors.billingAccent,
                        onPressed: acc.currentDue > 0
                            ? () => showRecordPaymentSheet(
                                  context,
                                  account: acc,
                                  channel: 'CityOffice',
                                  accentColor: NexusColors.billingAccent,
                                )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Generate Bill',
                        compact: true,
                        onPressed: () => _showGenerateBillSheet(context, acc),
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
    );
  }

  void _showGenerateBillSheet(
    BuildContext context,
    BillingAccountModel acc,
  ) {
    final localMinsCtrl = TextEditingController(text: '0');
    final stdMinsCtrl = TextEditingController(text: '0');
    final equipFeeCtrl = TextEditingController(text: '0.00');
    final baseRental = acc.type == ServiceType.broadband
        ? 225.00 * acc.connectionCount
        : acc.type == ServiceType.dialUp
            ? 130.00 * acc.connectionCount
            : 45.00 * acc.connectionCount;

    showNexusBottomSheet<void>(
      context,
      title: 'Generate Cycle Invoice',
      subtitle:
          '${formatAccountId(acc.accountId)} · Deposits are tracked on separate ledger',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final localCost =
              (double.tryParse(localMinsCtrl.text) ?? 0) * 0.02;
          final stdCost = (double.tryParse(stdMinsCtrl.text) ?? 0) * 0.05;
          final equipFee = double.tryParse(equipFeeCtrl.text) ?? 0;
          final subtotal = baseRental + localCost + stdCost + equipFee;
          final tax = double.parse((subtotal * 0.1224).toStringAsFixed(2));
          final total = subtotal + tax + acc.currentDue;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Local Mins', style: NexusTextStyles.caption()),
                              const SizedBox(height: 4),
                              TextField(
                                controller: localMinsCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('STD Mins', style: NexusTextStyles.caption()),
                              const SizedBox(height: 4),
                              TextField(
                                controller: stdMinsCtrl,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('Equipment Fee (USD)', style: NexusTextStyles.caption()),
                    const SizedBox(height: 4),
                    TextField(
                      controller: equipFeeCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const Divider(height: 22),
                    _CalcLine('Rental (${acc.connectionCount}L)', formatUsd(baseRental)),
                    _CalcLine('Call Usage + Equipment', formatUsd(localCost + stdCost + equipFee)),
                    _CalcLine('Service Tax (12.24%)', formatUsd(tax)),
                    _CalcLine('Previous Due Rolled Over', formatUsd(acc.currentDue)),
                    const Divider(height: 16),
                    _CalcLine('New Bill Total', formatUsd(total), bold: true),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: 'Publish Invoice (${formatUsd(total)})',
                color: NexusColors.billingAccent,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showNexusToast(
                    context,
                    'Published INV-2026-1299 for ${acc.accountId} (Static UI)',
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniAmountCol extends StatelessWidget {
  const _MiniAmountCol({
    required this.label,
    required this.value,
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

class _CalcLine extends StatelessWidget {
  const _CalcLine(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold ? NexusTextStyles.bodyMedium() : NexusTextStyles.caption(),
            ),
          ),
          Text(
            value,
            style: NexusTextStyles.monoCode(
              fontSize: bold ? 15 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
