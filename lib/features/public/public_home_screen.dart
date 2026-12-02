import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/demo_role_switcher_sheet.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Clean, compact Public landing screen with 1-row Quick Track and core Bento highlights.
class PublicHomeScreen extends StatefulWidget {
  const PublicHomeScreen({super.key});

  @override
  State<PublicHomeScreen> createState() => _PublicHomeScreenState();
}

class _PublicHomeScreenState extends State<PublicHomeScreen> {
  late final TextEditingController _trackController =
      TextEditingController(text: 'B0000000001');

  @override
  void dispose() {
    _trackController.dispose();
    super.dispose();
  }

  void _openQuickTrackResult() {
    final query = _trackController.text.trim().toUpperCase().replaceAll('-', '');
    final matchedOrder = NexusMockData.orders.where(
      (o) =>
          o.code == query ||
          (o.accountId != null && o.accountId!.toUpperCase() == query),
    );
    final order = matchedOrder.isNotEmpty
        ? matchedOrder.first
        : NexusMockData.orders.first;

    showNexusBottomSheet<void>(
      context,
      title: 'Order Status',
      subtitle: 'Live provisioning progress',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ServiceTypeBadge(type: order.type),
                StatusPill.forStatus(order.status),
              ],
            ),
            const SizedBox(height: 12),
            CopyableCodeBadge(rawCode: order.code, label: 'Order'),
            if (order.accountId != null) ...[
              const SizedBox(height: 8),
              CopyableCodeBadge(
                rawCode: order.accountId!,
                displayCode: formatAccountId(order.accountId!),
                label: 'Account',
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Territory: ${NexusMockData.cityName(order.cityCode)} (${order.cityCode})',
              style: NexusTextStyles.bodyMedium(),
            ),
            const SizedBox(height: 4),
            Text(
              'Plan: ${order.planName} · ${order.connectionCount} line(s)',
              style: NexusTextStyles.caption(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        // 1. Minimal Header
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              const NexusBrandMark(size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nexus',
                  style: NexusTextStyles.largeTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => context.push('/auth/login'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: NexusColors.surface,
                  foregroundColor: NexusColors.textPrimary,
                  side: const BorderSide(color: NexusColors.hairline),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  'Sign In',
                  style: NexusTextStyles.caption(color: NexusColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Quick Demo Switch',
                child: InkWell(
                  onTap: () => showDemoRoleSwitcher(
                    context,
                    currentRole: NexusRole.public,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: NexusRole.public.accent,
                        width: 2.0,
                      ),
                      color: NexusColors.surface,
                    ),
                    child: CircleAvatar(
                      backgroundColor:
                          NexusRole.public.accent.withValues(alpha: 0.12),
                      child: Icon(
                        CupertinoIcons.arrow_2_circlepath,
                        size: 17,
                        color: NexusRole.public.accent,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2. Compact 1-Row Quick Track Card
        BentoCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Track',
                style: NexusTextStyles.cardTitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _trackController,
                      style: NexusTextStyles.monoCode(fontSize: 14.5),
                      onSubmitted: (_) => _openQuickTrackResult(),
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
                      onPressed: _openQuickTrackResult,
                      style: FilledButton.styleFrom(
                        backgroundColor: NexusColors.publicAccent,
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
        const SizedBox(height: 12),

        // 3. 2-Column Bento Highlights
        Row(
          children: [
            Expanded(
              child: BentoMetricTile(
                title: 'Broadband',
                value: '\$225',
                subtitle: 'From /mo',
                accentColor: NexusColors.broadbandText,
                bars: const [0.35, 0.55, 0.45, 0.78, 0.68, 0.95],
                onTap: () => context.go('/public/plans'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BentoMetricTile(
                title: 'Bulk Waiver',
                value: '25–100%',
                subtitle: '10–51+ lines',
                accentColor: NexusColors.successText,
                bars: const [0.25, 0.50, 0.75, 1.0],
                onTap: () => context.go('/public/plans'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 4. Compact Services Card
        BentoCard(
          padding: const EdgeInsets.all(16),
          onTap: () => context.go('/public/plans'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Services',
                      style: NexusTextStyles.cardTitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const BentoChevronCircle(),
                ],
              ),
              const SizedBox(height: 12),
              const _ServiceLineRow(
                dotColor: NexusColors.broadbandText,
                name: 'Broadband',
                depositLabel: '\$500 deposit',
              ),
              const Divider(height: 16),
              const _ServiceLineRow(
                dotColor: NexusColors.dialUpText,
                name: 'Dial-Up',
                depositLabel: '\$325 deposit',
              ),
              const Divider(height: 16),
              const _ServiceLineRow(
                dotColor: NexusColors.landlineText,
                name: 'Landline',
                depositLabel: '\$250 deposit',
              ),
              const SizedBox(height: 10),
              Text(
                'Postpaid · 12.24% standard service tax',
                style: NexusTextStyles.caption(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ServiceLineRow extends StatelessWidget {
  const _ServiceLineRow({
    required this.dotColor,
    required this.name,
    required this.depositLabel,
  });

  final Color dotColor;
  final String name;
  final String depositLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            name,
            style: NexusTextStyles.bodyMedium(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          depositLabel,
          style: NexusTextStyles.monoCode(
            fontSize: 12.5,
            color: NexusColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
