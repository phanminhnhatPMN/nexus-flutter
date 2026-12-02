import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/billing_sheets.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Retail Collections screen for In-Store Billing (`RetailOutlet`) & Deposit Collection.
class RetailCollectionsScreen extends StatefulWidget {
  const RetailCollectionsScreen({super.key});

  @override
  State<RetailCollectionsScreen> createState() =>
      _RetailCollectionsScreenState();
}

class _RetailCollectionsScreenState extends State<RetailCollectionsScreen> {
  String _tab = 'billing';

  @override
  Widget build(BuildContext context) {
    final openBilling =
        NexusMockData.billingAccounts.where((a) => a.currentDue > 0).toList();
    final collectableDeposits = NexusMockData.deposits
        .where((d) => d.remainingToCollect > 0 || d.status == 'Waived')
        .toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Collections',
          subtitle: 'In-Store Bills & Deposits',
          role: NexusRole.retail,
        ),
        NexusSegmentedPill<String>(
          values: const ['billing', 'deposits'],
          selected: _tab,
          accentColor: NexusColors.retailAccentText,
          labelBuilder: (v) =>
              v == 'billing' ? 'In-Store Bills (${openBilling.length})' : 'Deposits (${collectableDeposits.length})',
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 14),
        if (_tab == 'billing')
          for (final account in openBilling) ...[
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
                    trailing: Text(
                      formatUsd(account.currentDue),
                      style: NexusTextStyles.metricHero(
                        fontSize: 20,
                        color: NexusColors.dangerText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(account.customerName, style: NexusTextStyles.sectionTitle()),
                  const SizedBox(height: 4),
                  CopyableCodeBadge(
                    rawCode: account.accountId,
                    displayCode: formatAccountId(account.accountId),
                  ),
                  const SizedBox(height: 12),
                  NexusPrimaryButton(
                    label: 'Collect at Counter (RetailOutlet)',
                    compact: true,
                    color: NexusColors.retailAccent,
                    icon: CupertinoIcons.money_dollar_circle_fill,
                    onPressed: () => showRecordPaymentSheet(
                      context,
                      account: account,
                      channel: 'RetailOutlet',
                      accentColor: NexusColors.retailAccent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ]
        else
          for (final dep in collectableDeposits) ...[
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
                    'Order ${dep.orderCode} (${dep.orderStatus}) · ${dep.connectionCount} lines · ${dep.bulkDiscountPercent}% waiver',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 10),
                  if (dep.remainingToCollect > 0)
                    NexusPrimaryButton(
                      label: dep.orderStatus == 'Feasible'
                          ? 'Collect Deposit (${formatUsd(dep.remainingToCollect)})'
                          : 'Awaiting Feasibility (${dep.orderStatus})',
                      compact: true,
                      color: NexusColors.retailAccent,
                      onPressed: dep.orderStatus == 'Feasible'
                          ? () => _showDepositCollectSheet(context, dep)
                          : null,
                    )
                  else
                    Text(
                      'No deposit collection required (100% Bulk Waived).',
                      style: NexusTextStyles.caption(color: NexusColors.successText),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  void _showDepositCollectSheet(BuildContext context, DepositLedgerModel dep) {
    var method = 'Cash';
    showNexusBottomSheet<void>(
      context,
      title: 'Collect Security Deposit',
      subtitle: 'Order ${dep.orderCode} · Due ${formatUsd(dep.remainingToCollect)}',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NexusSegmentedPill<String>(
                values: const ['Cash', 'BankTransfer', 'Cheque'],
                selected: method,
                accentColor: NexusColors.retailAccentText,
                labelBuilder: (v) => v == 'BankTransfer' ? 'Transfer' : v,
                onChanged: (v) => setModalState(() => method = v),
              ),
              const SizedBox(height: 12),
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reference Code', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextField(
                      decoration: InputDecoration(hintText: 'RCP-${dep.orderCode}'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: 'Confirm ${formatUsd(dep.remainingToCollect)} ($method)',
                color: NexusColors.retailAccent,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showNexusToast(
                    context,
                    'Collected ${formatUsd(dep.remainingToCollect)} for ${dep.orderCode} (Static UI)',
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
