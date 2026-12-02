import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Technical Activation Queue: verifies deposit clearance, picks hardware stock,
/// and issues 16-char Account ID.
class TechnicalActivationScreen extends StatelessWidget {
  const TechnicalActivationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final feasibleOrders =
        NexusMockData.orders.where((o) => o.status == 'Feasible').toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Activate',
          subtitle: 'Assign Hardware & Account ID',
          role: NexusRole.technical,
        ),
        for (final order in feasibleOrders) ...[
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: order.type),
                    StatusPill.forStatus(order.status),
                    StatusPill.forStatus(order.depositStatus),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${order.code} · ${order.customerName}',
                  style: NexusTextStyles.sectionTitle(),
                ),
                const SizedBox(height: 4),
                Text(
                  '${order.planName} · ${order.connectionCount} line(s) · City ${order.cityCode}',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 8),
                Text(
                  order.bulkDiscountPercent == 100
                      ? '100% Bulk Deposit Waived · Ready for immediate activation'
                      : 'Deposit cleared: ${formatUsd(order.depositCollected)} / ${formatUsd(order.depositRequired)}',
                  style: NexusTextStyles.bodyMedium(color: NexusColors.successText),
                ),
                const SizedBox(height: 12),
                NexusPrimaryButton(
                  label: 'Activate & Assign Account ID',
                  compact: true,
                  color: NexusColors.technicalAccent,
                  icon: CupertinoIcons.bolt_fill,
                  onPressed: () => _showActivateSheet(context, order),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  void _showActivateSheet(BuildContext context, OrderModel order) {
    var selectedProduct = NexusMockData.equipment.firstWhere(
      (e) => e.serviceType == order.type,
      orElse: () => NexusMockData.equipment.first,
    );
    final previewAccountId = '${order.type.code}${order.cityCode}000000000012';

    showNexusBottomSheet<void>(
      context,
      title: 'Activate Connection',
      subtitle: 'Order ${order.code} · Needs ${order.connectionCount} unit(s)',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final hasStock = selectedProduct.quantityInStock >= order.connectionCount;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Select Hardware SKU', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      initialValue: selectedProduct.id,
                      isExpanded: true,
                      items: [
                        for (final item in NexusMockData.equipment)
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              '${item.name} (Stock: ${item.quantityInStock})',
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) {
                          setModalState(() {
                            selectedProduct = NexusMockData.equipment
                                .firstWhere((e) => e.id == id);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Text('Generated 16-Char Account ID Preview',
                        style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    CopyableCodeBadge(
                      rawCode: previewAccountId,
                      displayCode: formatAccountId(previewAccountId),
                    ),
                    if (!hasStock) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Insufficient stock (${selectedProduct.quantityInStock} < ${order.connectionCount}). Choose another SKU or restock.',
                        style: NexusTextStyles.caption(color: NexusColors.dangerText),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: 'Confirm Activation',
                color: NexusColors.technicalAccent,
                onPressed: hasStock
                    ? () {
                        Navigator.of(ctx).pop();
                        showNexusToast(
                          context,
                          'Issued $previewAccountId (Static UI)',
                        );
                      }
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }
}
