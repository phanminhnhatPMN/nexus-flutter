import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Retail Requests & Orders screen featuring Dial-Up Landline rule and live Bulk Deposit calculator.
class RetailOrdersScreen extends StatefulWidget {
  const RetailOrdersScreen({super.key});

  @override
  State<RetailOrdersScreen> createState() => _RetailOrdersScreenState();
}

class _RetailOrdersScreenState extends State<RetailOrdersScreen> {
  String _tab = 'requests';

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        NexusPageHeader(
          title: 'Orders',
          subtitle: 'Requests & Order Confirmation',
          role: NexusRole.retail,
          trailingAction: FilledButton.icon(
            onPressed: () => _showNewRequestSheet(context),
            style: FilledButton.styleFrom(
              backgroundColor: NexusColors.retailAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(CupertinoIcons.plus, size: 16),
            label: const Text('Request'),
          ),
        ),
        NexusSegmentedPill<String>(
          values: const ['requests', 'orders'],
          selected: _tab,
          accentColor: NexusColors.retailAccentText,
          labelBuilder: (v) =>
              v == 'requests' ? 'Pending Requests (2)' : 'Confirmed Orders (${NexusMockData.orders.length})',
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 14),
        if (_tab == 'requests')
          for (final req in NexusMockData.pendingRequests) ...[
            _RequestCard(req: req),
            const SizedBox(height: 12),
          ]
        else
          for (final order in NexusMockData.orders) ...[
            _OrderCard(order: order),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  void _showNewRequestSheet(BuildContext context) {
    var selectedCustomer = NexusMockData.customers.first;
    var selectedPlan = NexusMockData.plans.first;
    var lines = 10;
    var hasLandline = false;

    showNexusBottomSheet<void>(
      context,
      title: 'New Service Request',
      subtitle: 'Enforces Dial-Up Landline rule & Bulk Deposit Waiver',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final grossDeposit = selectedPlan.type.standardDeposit * lines;
          final waiverPct = bulkDepositDiscountPercent(lines);
          final netDeposit = grossDeposit * (1 - waiverPct / 100.0);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Customer', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedCustomer.id,
                      isExpanded: true,
                      items: [
                        for (final c in NexusMockData.customers)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text('${c.code} · ${c.name}'),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) {
                          setModalState(() {
                            selectedCustomer = NexusMockData.customers
                                .firstWhere((c) => c.id == id);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Text('Service Plan', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedPlan.id,
                      isExpanded: true,
                      items: [
                        for (final p in NexusMockData.plans)
                          DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.name} (${p.type.code}) · ${formatUsd(p.price)}',
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) {
                          setModalState(() {
                            selectedPlan =
                                NexusMockData.plans.firstWhere((p) => p.id == id);
                          });
                        }
                      },
                    ),
                    if (selectedPlan.type == ServiceType.dialUp) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: NexusColors.dialUpBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Existing Nexus Landline?',
                                    style: NexusTextStyles.bodyMedium(
                                      color: NexusColors.dialUpText,
                                    ),
                                  ),
                                  Text(
                                    hasLandline
                                        ? 'Technical checks Internet only'
                                        : 'Technical must assess Landline + Dial-Up',
                                    style: NexusTextStyles.caption(),
                                  ),
                                ],
                              ),
                            ),
                            CupertinoSwitch(
                              value: hasLandline,
                              onChanged: (v) => setModalState(() => hasLandline = v),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Connection Lines', style: NexusTextStyles.caption()),
                              Text(
                                '$lines line(s)',
                                style: NexusTextStyles.monoCode(fontSize: 16),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final preset in const [1, 10, 15, 51])
                              ChoiceChip(
                                label: Text('$preset'),
                                selected: lines == preset,
                                onSelected: (_) => setModalState(() => lines = preset),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              BentoCard(
                padding: const EdgeInsets.all(14),
                backgroundColor: NexusColors.surfaceMuted,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ESTIMATED BULK DEPOSIT QUOTE', style: NexusTextStyles.eyebrow()),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Gross ${formatUsd(grossDeposit)} · $waiverPct% Waiver',
                            style: NexusTextStyles.caption(),
                          ),
                        ),
                        Text(
                          formatUsd(netDeposit),
                          style: NexusTextStyles.metricHero(
                            fontSize: 20,
                            color: NexusColors.successText,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: 'Submit Service Request',
                color: NexusColors.retailAccent,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showNexusToast(
                    context,
                    'Created request #106 for ${selectedCustomer.code} (Static UI)',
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

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.req});

  final ServiceRequestModel req;

  @override
  Widget build(BuildContext context) {
    final waiver = bulkDepositDiscountPercent(req.connectionCount);
    final requiredDeposit =
        req.type.standardDeposit * req.connectionCount * (1 - waiver / 100.0);

    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: req.type),
              StatusPill(
                label: 'REQ-#${req.id}',
                textColor: NexusColors.warningText,
                backgroundColor: NexusColors.warningBg,
              ),
            ],
            trailing: Text(
              '${req.connectionCount} line(s)',
              style: NexusTextStyles.monoCode(),
            ),
          ),
          const SizedBox(height: 10),
          Text(req.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 2),
          Text(
            '${req.planName} · ${NexusMockData.cityName(req.cityCode)} (${req.cityCode})',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 8),
          Text(
            'Deposit Required: ${formatUsd(requiredDeposit)} ($waiver% bulk waiver)',
            style: NexusTextStyles.bodyMedium(color: NexusColors.successText),
          ),
          if (req.type == ServiceType.dialUp) ...[
            const SizedBox(height: 4),
            Text(
              req.hasNexusLandline
                  ? 'Has Nexus Landline'
                  : 'No Nexus Landline · Dual feasibility needed',
              style: NexusTextStyles.caption(color: NexusColors.dialUpText),
            ),
          ],
          const SizedBox(height: 12),
          NexusPrimaryButton(
            label: 'Confirm -> Issue ${req.type.code} Order ID',
            compact: true,
            color: NexusColors.retailAccent,
            icon: CupertinoIcons.checkmark_seal_fill,
            onPressed: () => showNexusToast(
              context,
              'Confirmed REQ-#${req.id} -> ${req.type.code}0000000006 (Static UI)',
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final canCancel = order.status == 'Pending' || order.status == 'Feasible';
    return BentoCard(
      onTap: () => showOrderDetailSheet(context, order),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.type),
              StatusPill.forStatus(order.status),
            ],
            trailing: const BentoChevronCircle(),
          ),
          const SizedBox(height: 10),
          Text(order.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            '${order.planName} · ${order.connectionCount} line(s) · Deposit ${order.depositStatus}',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 8),
          CopyableCodeBadge(rawCode: order.code, label: 'Order'),
          if (canCancel) ...[
            const SizedBox(height: 12),
            NexusSecondaryButton(
              label: 'Cancel Unactivated Order',
              compact: true,
              foregroundColor: NexusColors.dangerText,
              onPressed: () => showNexusToast(
                context,
                'Marked order ${order.code} as Cancelled (Static UI)',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
