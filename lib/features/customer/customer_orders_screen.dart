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

/// Customer Orders & Service Rating (1–5 stars) list.
class CustomerOrdersScreen extends StatelessWidget {
  const CustomerOrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Customer CUS-000001 orders + one unrated Connected preview order so rating CTA is easy to demo.
    final customerOrders = [
      NexusMockData.orders[0],
      OrderModel(
        code: 'D0000000009',
        requestId: 95,
        status: 'Connected',
        customerName: 'Tran Minh B',
        customerCode: 'CUS-000001',
        customerPhone: '+84912345678',
        cityCode: '102',
        address: 'Branch Office, District 1, HCMC',
        planName: 'Dial-Up 60 Hours',
        type: ServiceType.dialUp,
        connectionCount: 1,
        snapshotPrice: 130.00,
        hasNexusLandline: true,
        createdAt: '2026-10-01 09:00 UTC',
        depositStatus: 'Collected',
        depositCollected: 325.00,
        depositRequired: 325.00,
        bulkDiscountPercent: 0,
        accountId: 'D102000000000009',
        activatedAt: '2026-10-02 09:00 UTC',
        assignedProductName: 'VDSL2 Dual-Band Modem',
        timeline: const [
          OrderTimelineEntry(
            status: 'Pending',
            at: '2026-10-01 09:00 UTC',
            actor: 'retail.demo',
            note: 'Existing Nexus Landline verified.',
          ),
          OrderTimelineEntry(
            status: 'Connected',
            at: '2026-10-02 09:00 UTC',
            actor: 'technical.demo',
            note: 'Issued Account D102000000000009.',
          ),
        ],
      ),
    ];

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'My Orders',
          subtitle: 'Track Provisioning & Rate Service',
          eyebrow: 'CUS-000001',
          role: NexusRole.customer,
        ),
        for (final order in customerOrders) ...[
          BentoCard(
            onTap: () => showOrderDetailSheet(context, order, allowRating: true),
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
                Text(order.planName, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 4),
                Text(
                  '${order.connectionCount} line(s) · ${NexusMockData.cityName(order.cityCode)} · ${formatUsd(order.snapshotPrice)}/cycle',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CopyableCodeBadge(rawCode: order.code, label: 'Order'),
                    if (order.accountId != null)
                      CopyableCodeBadge(
                        rawCode: order.accountId!,
                        displayCode: formatAccountId(order.accountId!),
                        label: 'Account',
                      ),
                  ],
                ),
                const Divider(height: 22),
                if (order.feedbackRating != null)
                  Row(
                    children: [
                      for (var s = 0; s < 5; s++)
                        Icon(
                          s < order.feedbackRating!
                              ? CupertinoIcons.star_fill
                              : CupertinoIcons.star,
                          size: 16,
                          color: NexusColors.retailAccent,
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          order.feedbackComment ?? 'Feedback recorded',
                          style: NexusTextStyles.caption(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  )
                else
                  NexusPrimaryButton(
                    label: 'Rate Service (1–5 Stars)',
                    compact: true,
                    color: NexusColors.customerAccent,
                    icon: CupertinoIcons.star_fill,
                    onPressed: () => showFeedbackRatingSheet(context, order),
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
