import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Billing Security Deposit Ledger screen (`Collect` & `Refund` per Order).
class BillingDepositsScreen extends StatelessWidget {
  const BillingDepositsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final totalHeld = NexusMockData.deposits.fold<double>(
      0,
      (sum, d) => sum + d.balanceHeld,
    );
    final refundQueueCount =
        NexusMockData.deposits.where((d) => d.status == 'RefundPending').length;

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Deposits',
          subtitle: 'Order Security Deposit Ledger & Refunds',
          eyebrow: 'BILLING LEDGER',
          role: NexusRole.billing,
        ),
        Row(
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
                value: '$refundQueueCount order',
                subtitle: 'Ready for payout disbursement',
                accentColor: NexusColors.infoText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (final dep in NexusMockData.deposits) ...[
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: dep.type),
                    StatusPill.forStatus(dep.status),
                  ],
                  trailing: Text(
                    '${dep.bulkDiscountPercent}% off',
                    style: NexusTextStyles.monoCode(
                      fontSize: 12,
                      color: NexusColors.successText,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(dep.customerName, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    CopyableCodeBadge(rawCode: dep.orderCode, label: 'Order'),
                    if (dep.accountId != null)
                      CopyableCodeBadge(
                        rawCode: dep.accountId!,
                        displayCode: formatAccountId(dep.accountId!),
                      ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _LedgerCol('Gross', formatUsd(dep.grossDeposit)),
                    ),
                    Expanded(
                      child: _LedgerCol('Required', formatUsd(dep.requiredAmount)),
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
                if (dep.status == 'RefundPending' ||
                    (dep.remainingToCollect > 0 && dep.orderStatus == 'Feasible')) ...[
                  const SizedBox(height: 12),
                  NexusPrimaryButton(
                    label: dep.status == 'RefundPending'
                        ? 'Refund ${formatUsd(dep.balanceHeld)}'
                        : 'Collect ${formatUsd(dep.remainingToCollect)}',
                    compact: true,
                    color: dep.status == 'RefundPending'
                        ? NexusColors.infoText
                        : NexusColors.billingAccent,
                    icon: dep.status == 'RefundPending'
                        ? CupertinoIcons.arrow_uturn_left_circle_fill
                        : CupertinoIcons.money_dollar_circle_fill,
                    onPressed: () => _showDepositActionSheet(
                      context,
                      dep,
                      isRefund: dep.status == 'RefundPending',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  void _showDepositActionSheet(
    BuildContext context,
    DepositLedgerModel dep, {
    required bool isRefund,
  }) {
    var method = 'BankTransfer';
    final amount = isRefund ? dep.balanceHeld : dep.remainingToCollect;

    showNexusBottomSheet<void>(
      context,
      title: isRefund ? 'Disburse Deposit Refund' : 'Collect Security Deposit',
      subtitle: 'Order ${dep.orderCode} · ${formatUsd(amount)}',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NexusSegmentedPill<String>(
                values: const ['Cash', 'BankTransfer', 'Cheque'],
                selected: method,
                accentColor: NexusColors.billingAccent,
                labelBuilder: (v) => v == 'BankTransfer' ? 'Transfer' : v,
                onChanged: (v) => setModalState(() => method = v),
              ),
              const SizedBox(height: 12),
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reference & Voucher Note', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextField(
                      decoration: InputDecoration(
                        hintText: isRefund
                            ? 'REFUND-${dep.orderCode}'
                            : 'DEP-${dep.orderCode}',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: isRefund
                    ? 'Confirm Refund ${formatUsd(amount)}'
                    : 'Confirm Collection ${formatUsd(amount)}',
                color: NexusColors.billingAccent,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showNexusToast(
                    context,
                    '${isRefund ? 'Refunded' : 'Collected'} ${formatUsd(amount)} via $method (Static UI)',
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
