import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Customer Portal Overview & Quick Order Lookup (`CUS-000001`).
class CustomerOverviewScreen extends StatefulWidget {
  const CustomerOverviewScreen({super.key});

  @override
  State<CustomerOverviewScreen> createState() => _CustomerOverviewScreenState();
}

class _CustomerOverviewScreenState extends State<CustomerOverviewScreen> {
  final _trackController = TextEditingController(text: 'B0000000001');

  @override
  void dispose() {
    _trackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryOrder = NexusMockData.orders.first;
    final primaryAccount = NexusMockData.billingAccounts.first;

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Summary',
          subtitle: 'CUS-000001 · Tran Minh B',
          eyebrow: 'CUSTOMER PORTAL',
          role: NexusRole.customer,
        ),
        // Active Order Hero Ring Card
        BentoCard(
          onTap: () => showOrderDetailSheet(context, primaryOrder, allowRating: true),
          child: Row(
            children: [
              const NexusActivityRing(
                progress: 1.0,
                color: NexusColors.customerAccentBright,
                size: 82,
                strokeWidth: 10,
                centerIcon: CupertinoIcons.checkmark_alt,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Active Order',
                            style: NexusTextStyles.caption(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusPill.forStatus(primaryOrder.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      primaryOrder.code,
                      style: NexusTextStyles.monoCode(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${primaryOrder.planName} · ${primaryOrder.connectionCount} lines',
                      style: NexusTextStyles.bodyMedium(),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (var i = 0; i < 5; i++)
                          const Icon(
                            CupertinoIcons.star_fill,
                            size: 14,
                            color: NexusColors.retailAccent,
                          ),
                        const SizedBox(width: 6),
                        Text('Rated 5/5', style: NexusTextStyles.caption()),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 2-Column Bento Metrics
        Row(
          children: [
            Expanded(
              child: BentoMetricTile(
                title: 'Current Due',
                value: formatUsd(primaryAccount.currentDue),
                subtitle: 'INV-2026-1201',
                accentColor: NexusColors.dangerText,
                onTap: () => context.go('/customer/bills'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BentoMetricTile(
                title: 'Deposit Held',
                value: formatUsd(primaryAccount.depositHeld),
                subtitle: '25% bulk off',
                accentColor: NexusColors.publicAccent,
                onTap: () => context.go('/customer/bills'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Compact 1-Row Order Tracker
        BentoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Track Order', style: NexusTextStyles.cardTitle()),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _trackController,
                      style: NexusTextStyles.monoCode(fontSize: 14.5),
                      onSubmitted: (_) {
                        final q = _trackController.text.trim().toUpperCase();
                        final match = NexusMockData.orders.where(
                          (o) =>
                              o.code == q ||
                              (o.accountId != null &&
                                  o.accountId!.toUpperCase() == q),
                        );
                        showOrderDetailSheet(
                          context,
                          match.isNotEmpty ? match.first : primaryOrder,
                          allowRating: true,
                        );
                      },
                      decoration: const InputDecoration(
                        hintText: 'Order ID or Account ID',
                        prefixIcon: Icon(CupertinoIcons.search, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: FilledButton(
                      onPressed: () {
                        final q = _trackController.text.trim().toUpperCase();
                        final match = NexusMockData.orders.where(
                          (o) =>
                              o.code == q ||
                              (o.accountId != null &&
                                  o.accountId!.toUpperCase() == q),
                        );
                        showOrderDetailSheet(
                          context,
                          match.isNotEmpty ? match.first : primaryOrder,
                          allowRating: true,
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: NexusColors.customerAccent,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      child: const Icon(CupertinoIcons.arrow_right, size: 20),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
