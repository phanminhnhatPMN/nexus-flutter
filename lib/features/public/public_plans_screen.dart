import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Public service catalog filterable by All / Broadband / Dial-Up / Landline.
class PublicPlansScreen extends StatefulWidget {
  const PublicPlansScreen({super.key});

  @override
  State<PublicPlansScreen> createState() => _PublicPlansScreenState();
}

class _PublicPlansScreenState extends State<PublicPlansScreen> {
  String _selectedFilter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final plans = NexusMockData.plans.where((p) {
      if (_selectedFilter == 'ALL') return true;
      return p.type.code == _selectedFilter;
    }).toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Plans',
          subtitle: 'Broadband, Dial-Up & Landline',
          role: NexusRole.public,
        ),
        NexusSegmentedPill<String>(
          values: const ['ALL', 'B', 'D', 'T'],
          selected: _selectedFilter,
          accentColor: NexusColors.publicAccent,
          labelBuilder: (code) => switch (code) {
            'ALL' => 'All',
            'B' => 'Broadband',
            'D' => 'Dial-Up',
            _ => 'Landline',
          },
          onChanged: (val) => setState(() => _selectedFilter = val),
        ),
        const SizedBox(height: 14),
        for (final plan in plans) ...[
          BentoCard(
            onTap: () => _showPlanSpecSheet(context, plan),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: plan.type),
                  ],
                  trailing: Text(
                    formatUsd(plan.price),
                    style: NexusTextStyles.metricHero(
                      fontSize: 19,
                      color: NexusColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(plan.name, style: NexusTextStyles.sectionTitle()),
                    ),
                    const BentoChevronCircle(),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _concisePlanSummary(plan),
                  style: NexusTextStyles.caption(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  String _concisePlanSummary(ServicePlanModel plan) {
    final parts = <String>[plan.validityLabel];
    if (plan.speedKbps != null) {
      parts.add('${plan.speedKbps} Kbps');
    } else if (plan.hoursAllowance != null) {
      parts.add('${plan.hoursAllowance} hrs');
    } else {
      parts.add('Local ${formatUsd(plan.localCallRate)}/m');
    }
    parts.add('${formatUsd(plan.type.standardDeposit)} deposit');
    return parts.join(' · ');
  }

  void _showPlanSpecSheet(BuildContext context, ServicePlanModel plan) {
    showNexusBottomSheet<void>(
      context,
      title: plan.name,
      subtitle: '${plan.type.label} (${plan.type.code}) · ${plan.validityLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.description, style: NexusTextStyles.body()),
                const Divider(height: 20),
                _Row('Rental Tariff', formatUsd(plan.price)),
                _Row('Standard Security Deposit', formatUsd(plan.type.standardDeposit)),
                _Row('Service Tax', '12.24% (postpaid bill)'),
                _Row('Bulk Deposit Waiver', '25% (10–14) up to 100% (51+)'),
                if (plan.type == ServiceType.dialUp)
                  _Row('Requirement', 'Nexus Landline required'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Sign In / Visit Retail to Order',
            color: NexusColors.publicAccent,
            icon: CupertinoIcons.person_badge_plus,
            onPressed: () {
              Navigator.of(context).pop();
              context.push('/auth/login');
            },
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: NexusTextStyles.caption())),
          Text(value, style: NexusTextStyles.bodyMedium()),
        ],
      ),
    );
  }
}
