import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Admin Executive / Quick Ops Dashboard with 2x2 Bento KPI grid & low stock alerts.
class AdminOverviewScreen extends StatelessWidget {
  const AdminOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final activeConnCount =
        NexusMockData.connections.where((c) => c.status == 'Active').length;
    final pendingOrderCount =
        NexusMockData.orders.where((o) => o.status == 'Pending').length;
    final lowStockItems =
        NexusMockData.equipment.where((e) => e.isLowStock).toList();
    final depositsHeld = NexusMockData.deposits
        .fold<double>(0, (sum, d) => sum + d.balanceHeld);

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Executive',
          subtitle: 'Overview & Stock Alerts',
          role: NexusRole.admin,
        ),
        Row(
          children: [
            Expanded(
              child: BentoMetricTile(
                title: 'Active Lines',
                value: '$activeConnCount acct',
                subtitle: '10+ corporate lines online',
                accentColor: NexusColors.successText,
                bars: const [0.4, 0.55, 0.65, 0.72, 0.9, 1.0],
                onTap: () => context.go('/admin/directory'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BentoMetricTile(
                title: 'Pending Queue',
                value: '$pendingOrderCount order',
                subtitle: 'Awaiting feasibility check',
                accentColor: NexusColors.warningText,
                bars: const [0.7, 0.5, 0.85, 0.45, 0.3],
                onTap: () => context.go('/admin/catalog'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: BentoMetricTile(
                title: 'Low Stock',
                value: '${lowStockItems.length} SKUs',
                subtitle: 'Below 5 units threshold',
                accentColor: NexusColors.dangerText,
                onTap: () => context.go('/admin/catalog'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BentoMetricTile(
                title: 'Deposits Held',
                value: formatUsd(depositsHeld),
                subtitle: 'Refundable escrow balance',
                accentColor: NexusColors.publicAccent,
                onTap: () => context.go('/admin/catalog'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('LOW STOCK ALERTS', style: NexusTextStyles.eyebrow()),
        ),
        for (final item in lowStockItems) ...[
          BentoCard(
            onTap: () => context.go('/admin/catalog'),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: NexusColors.dangerBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    CupertinoIcons.exclamationmark_triangle_fill,
                    color: NexusColors.dangerText,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: NexusTextStyles.cardTitle()),
                      const SizedBox(height: 2),
                      Text(
                        '${item.quantityInStock} left · ${item.allocatedCount} allocated',
                        style: NexusTextStyles.caption(),
                      ),
                    ],
                  ),
                ),
                StatusPill.forStatus('Low Stock'),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        BentoCard(
          onTap: () => context.go('/admin/catalog'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pending Plan Change Approvals',
                      style: NexusTextStyles.cardTitle(),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${NexusMockData.planChanges.length} requests ready for executive review',
                      style: NexusTextStyles.caption(),
                    ),
                  ],
                ),
              ),
              const BentoChevronCircle(),
            ],
          ),
        ),
      ],
    );
  }
}
