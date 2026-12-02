import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Shared payment recording sheet used by Customer (CustomerPortal), Retail (RetailOutlet),
/// and Billing (CityOffice).
Future<void> showRecordPaymentSheet(
  BuildContext context, {
  required BillingAccountModel account,
  required String channel,
  required Color accentColor,
}) {
  var fullBalance = true;
  final amountController =
      TextEditingController(text: account.currentDue.toStringAsFixed(2));
  final noteController = TextEditingController(
    text: channel == 'CustomerPortal'
        ? 'Online payment via Customer Portal'
        : 'Counter settlement',
  );

  return showNexusBottomSheet<void>(
    context,
    title: 'Record Payment',
    subtitle:
        '${formatAccountId(account.accountId)} · Channel: $channel · Due ${formatUsd(account.currentDue)}',
    child: StatefulBuilder(
      builder: (ctx, setState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NexusSegmentedPill<bool>(
              values: const [true, false],
              selected: fullBalance,
              accentColor: accentColor,
              labelBuilder: (isFull) => isFull ? 'Full Balance' : 'Partial Amount',
              onChanged: (val) {
                setState(() {
                  fullBalance = val;
                  if (val) {
                    amountController.text = account.currentDue.toStringAsFixed(2);
                  }
                });
              },
            ),
            const SizedBox(height: 14),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Amount (USD)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: amountController,
                    enabled: !fullBalance,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: NexusTextStyles.monoCode(fontSize: 16),
                    decoration: const InputDecoration(prefixText: '\$ '),
                  ),
                  const SizedBox(height: 12),
                  Text('Payment Note', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(hintText: 'Reference or note'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: 'Confirm \$${amountController.text} Payment',
              color: accentColor,
              icon: CupertinoIcons.checkmark_shield_fill,
              onPressed: () {
                Navigator.of(ctx).pop();
                showNexusToast(
                  context,
                  'Recorded \$${amountController.text} via $channel (Static UI)',
                );
              },
            ),
          ],
        );
      },
    ),
  );
}

/// Shared Invoice & Payment History modal sheet across Customer & Billing.
Future<void> showAccountInvoicesSheet(
  BuildContext context,
  BillingAccountModel account,
) {
  return showNexusBottomSheet<void>(
    context,
    title: account.customerName,
    subtitle: '${formatAccountId(account.accountId)} · ${account.planName}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('INVOICES (${account.invoices.length})', style: NexusTextStyles.eyebrow()),
        ),
        for (final inv in account.invoices) ...[
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(inv.invoiceNumber, style: NexusTextStyles.monoCode()),
                    const Spacer(),
                    StatusPill.forStatus(inv.status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(inv.periodLabel, style: NexusTextStyles.caption()),
                const Divider(height: 18),
                _AmountRow('Rental & Usage', formatUsd(inv.rentalAmount + inv.callUsageAmount)),
                _AmountRow('Equipment Fee', formatUsd(inv.equipmentFee)),
                _AmountRow('Service Tax (12.24%)', formatUsd(inv.taxAmount)),
                _AmountRow('Total Amount', formatUsd(inv.totalAmount), bold: true),
                _AmountRow('Paid', formatUsd(inv.paidAmount)),
                _AmountRow('Due Balance', formatUsd(inv.dueAmount), highlightDanger: inv.dueAmount > 0),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('PAYMENT HISTORY (${account.payments.length})', style: NexusTextStyles.eyebrow()),
        ),
        if (account.payments.isEmpty)
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Text('No payments recorded yet.', style: NexusTextStyles.caption()),
          )
        else
          for (final pay in account.payments) ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(pay.receiptCode, style: NexusTextStyles.monoCode()),
                      const Spacer(),
                      Text(
                        formatUsd(pay.amount),
                        style: NexusTextStyles.monoCode(color: NexusColors.successText),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${pay.channel} · ${pay.invoiceNumber} · ${pay.paidAt}', style: NexusTextStyles.caption()),
                  const SizedBox(height: 4),
                  Text(pay.note, style: NexusTextStyles.body()),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    ),
  );
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(this.label, this.value, {this.bold = false, this.highlightDanger = false});

  final String label;
  final String value;
  final bool bold;
  final bool highlightDanger;

  @override
  Widget build(BuildContext context) {
    final valColor = highlightDanger ? NexusColors.dangerText : NexusColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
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
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: valColor,
            ),
          ),
        ],
      ),
    );
  }
}
