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

/// Shared profile & Quick Demo Switch screen across all 5 authenticated role shells.
class RoleProfileScreen extends StatelessWidget {
  const RoleProfileScreen({super.key, required this.role});

  final NexusRole role;

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        NexusPageHeader(
          title: 'Profile',
          subtitle: role.subtitle,
          role: role,
        ),
        BentoCard(
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: role.accent, width: 2.2),
                ),
                child: CircleAvatar(
                  backgroundColor: role.accent.withValues(alpha: 0.14),
                  child: Text(
                    role.label.substring(0, 1),
                    style: NexusTextStyles.title2(
                      color: role == NexusRole.retail
                          ? NexusColors.retailAccentText
                          : role.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(role.displayName, style: NexusTextStyles.sectionTitle()),
                    const SizedBox(height: 2),
                    Text(
                      '@${role.demoUsername}',
                      style: NexusTextStyles.monoCode(
                        fontSize: 12.5,
                        color: NexusColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill.forStatus('Active'),
                        if (role == NexusRole.customer)
                          const CopyableCodeBadge(rawCode: 'CUS-000001'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('QUICK DEMO SWITCH', style: NexusTextStyles.eyebrow()),
        ),
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.25,
            children: [
              for (final item in NexusRole.values)
                _QuickRoleTile(
                  role: item,
                  isCurrent: item == role,
                  onTap: () => context.go(item.defaultRoute),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Grouped Apple Settings-style action card
        BentoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingsActionRow(
                icon: CupertinoIcons.play_circle,
                iconColor: NexusColors.publicAccent,
                label: 'Replay Launch Animation',
                onTap: () => context.go('/splash'),
              ),
              const Divider(height: 1, indent: 50),
              _SettingsActionRow(
                icon: CupertinoIcons.square_arrow_left,
                iconColor: NexusColors.dangerText,
                label: 'Sign Out',
                textColor: NexusColors.dangerText,
                onTap: () {
                  showNexusToast(context, 'Signed out of ${role.demoUsername}');
                  context.go('/public/home');
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            'Demo password: Nexus-Demo-2026!',
            style: NexusTextStyles.caption(color: NexusColors.textTertiary),
          ),
        ),
      ],
    );
  }
}

class _QuickRoleTile extends StatelessWidget {
  const _QuickRoleTile({
    required this.role,
    required this.isCurrent,
    required this.onTap,
  });

  final NexusRole role;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = role == NexusRole.retail ? NexusColors.retailAccentText : role.accent;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? role.accent.withValues(alpha: 0.14)
              : NexusColors.surfaceMuted,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isCurrent ? role.accent : NexusColors.hairline,
            width: isCurrent ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: role.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    role.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NexusTextStyles.bodyMedium(
                      color: isCurrent ? fg : NexusColors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  Text(
                    role.demoUsername,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NexusTextStyles.monoCode(
                      fontSize: 10.5,
                      color: NexusColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.textColor = NexusColors.textPrimary,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: NexusTextStyles.bodyMedium(color: textColor)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const BentoChevronCircle(),
          ],
        ),
      ),
    );
  }
}
