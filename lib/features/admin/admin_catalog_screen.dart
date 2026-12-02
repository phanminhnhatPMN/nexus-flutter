import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Admin Quick Ops screen for viewing Plans & Hardware Stock + approving Plan Changes.
class AdminCatalogScreen extends StatefulWidget {
  const AdminCatalogScreen({super.key});

  @override
  State<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends State<AdminCatalogScreen> {
  String _tab = 'catalog';

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Catalog',
          subtitle: 'Plans, Stock Levels & Plan Change Approvals',
          eyebrow: 'ADMIN OPERATIONS',
          role: NexusRole.admin,
        ),
        NexusSegmentedPill<String>(
          values: const ['catalog', 'plan-changes'],
          selected: _tab,
          accentColor: NexusColors.adminAccent,
          labelBuilder: (v) => v == 'catalog'
              ? 'Plans & Stock'
              : 'Plan Changes (${NexusMockData.planChanges.length})',
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 14),
        if (_tab == 'catalog') ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('HARDWARE STOCK LEVELS', style: NexusTextStyles.eyebrow()),
          ),
          for (final item in NexusMockData.equipment) ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BentoHeaderRow(
                    badges: [
                      ServiceTypeBadge(type: item.serviceType),
                      if (item.isLowStock) StatusPill.forStatus('Low Stock'),
                    ],
                    trailing: Text(
                      '${item.quantityInStock} in stock',
                      style: NexusTextStyles.monoCode(
                        color: item.isLowStock
                            ? NexusColors.dangerText
                            : NexusColors.successText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(item.name, style: NexusTextStyles.cardTitle()),
                  const SizedBox(height: 4),
                  Text(
                    '${item.description} · Replacement ${formatUsd(item.replacementPrice)}',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (item.quantityInStock / 30).clamp(0.08, 1.0),
                      minHeight: 7,
                      backgroundColor: NexusColors.surfaceMuted,
                      color: item.isLowStock
                          ? NexusColors.dangerText
                          : NexusColors.adminAccent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('SERVICE PLANS (${NexusMockData.plans.length})',
                style: NexusTextStyles.eyebrow()),
          ),
          for (final plan in NexusMockData.plans) ...[
            BentoCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  ServiceTypeBadge(type: plan.type),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(plan.name, style: NexusTextStyles.cardTitle()),
                        Text(plan.validityLabel, style: NexusTextStyles.caption()),
                      ],
                    ),
                  ),
                  Text(formatUsd(plan.price), style: NexusTextStyles.monoCode()),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ] else ...[
          for (final req in NexusMockData.planChanges) ...[
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BentoHeaderRow(
                    badges: [
                      ServiceTypeBadge(type: req.type),
                      StatusPill.forStatus(req.status),
                    ],
                    trailing: Text('#${req.id}', style: NexusTextStyles.monoCode()),
                  ),
                  const SizedBox(height: 10),
                  Text(req.customerName, style: NexusTextStyles.sectionTitle()),
                  const SizedBox(height: 4),
                  Text(
                    '${req.currentPlanName} -> ${req.targetPlanName}',
                    style: NexusTextStyles.bodyMedium(color: NexusColors.adminAccent),
                  ),
                  const SizedBox(height: 4),
                  CopyableCodeBadge(
                    rawCode: req.accountId,
                    displayCode: formatAccountId(req.accountId),
                  ),
                  const SizedBox(height: 8),
                  Text(req.note, style: NexusTextStyles.caption()),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: NexusPrimaryButton(
                          label: 'Approve',
                          compact: true,
                          color: NexusColors.successText,
                          icon: CupertinoIcons.checkmark_alt,
                          onPressed: () => showNexusToast(
                            context,
                            'Approved plan change #${req.id} (Static UI)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NexusSecondaryButton(
                          label: 'Reject',
                          compact: true,
                          foregroundColor: NexusColors.dangerText,
                          onPressed: () => showNexusToast(
                            context,
                            'Rejected plan change #${req.id} (Static UI)',
                            isError: true,
                          ),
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
      ],
    );
  }
}
