import 'package:flutter/cupertino.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/billing_sheets.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Customer Bills & Online Payment screen (`CustomerPortal` channel).
class CustomerBillsScreen extends StatelessWidget {
  const CustomerBillsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final customerAccounts = NexusMockData.billingAccounts
        .where((a) => a.customerCode == 'CUS-000001')
        .toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Bills',
          subtitle: 'Invoices, 12.24% Tax & Online Settlement',
          eyebrow: 'CUSTOMER BILLING',
          role: NexusRole.customer,
        ),
        for (final account in customerAccounts) ...[
          BentoCard(
            onTap: () => showAccountInvoicesSheet(context, account),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: account.type),
                    StatusPill.forStatus(account.invoiceStatus),
                  ],
                  trailing: const BentoChevronCircle(),
                ),
                const SizedBox(height: 10),
                Text(account.planName, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 6),
                CopyableCodeBadge(
                  rawCode: account.accountId,
                  displayCode: formatAccountId(account.accountId),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    NexusActivityRing(
                      progress: account.paymentProgress,
                      color: account.currentDue > 0
                          ? NexusColors.customerAccentBright
                          : NexusColors.successText,
                      size: 74,
                      strokeWidth: 8,
                      centerLabel:
                          '${(account.paymentProgress * 100).round()}%',
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Balance Due', style: NexusTextStyles.caption()),
                          Text(
                            formatUsd(account.currentDue),
                            style: NexusTextStyles.metricHero(
                              fontSize: 24,
                              color: account.currentDue > 0
                                  ? NexusColors.dangerText
                                  : NexusColors.successText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Total ${formatUsd(account.currentTotal)} · Paid ${formatUsd(account.currentPaid)}',
                            style: NexusTextStyles.caption(),
                          ),
                          Text(
                            'Deposit Held: ${formatUsd(account.depositHeld)}',
                            style: NexusTextStyles.caption(
                              color: NexusColors.publicAccent,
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
                        label: account.currentDue > 0 ? 'Pay Now' : 'Paid in Full',
                        compact: true,
                        color: NexusColors.customerAccent,
                        icon: CupertinoIcons.creditcard_fill,
                        onPressed: account.currentDue > 0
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
                        label: 'History (${account.invoices.length})',
                        compact: true,
                        onPressed: () => showAccountInvoicesSheet(context, account),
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
}
