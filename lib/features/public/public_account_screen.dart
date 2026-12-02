import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Public Account tab providing Sign In, Registration, and a compact grouped Demo Switcher.
class PublicAccountScreen extends StatelessWidget {
  const PublicAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authenticatedRoles =
        NexusRole.values.where((r) => r != NexusRole.public).toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Account',
          subtitle: 'Sign in or switch demo portal',
          role: NexusRole.public,
        ),
        BentoCard(
          child: Row(
            children: [
              Expanded(
                child: NexusPrimaryButton(
                  label: 'Sign In',
                  color: NexusColors.publicAccent,
                  icon: CupertinoIcons.arrow_right_circle_fill,
                  onPressed: () => context.push('/auth/login'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NexusSecondaryButton(
                  label: 'Register',
                  icon: CupertinoIcons.person_add,
                  onPressed: () => context.push('/auth/register'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('DEMO PORTALS', style: NexusTextStyles.eyebrow()),
        ),
        BentoCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < authenticatedRoles.length; i++) ...[
                _RolePortalRow(role: authenticatedRoles[i]),
                if (i != authenticatedRoles.length - 1)
                  const Divider(height: 1, indent: 64),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RolePortalRow extends StatelessWidget {
  const _RolePortalRow({required this.role});

  final NexusRole role;

  @override
  Widget build(BuildContext context) {
    final fg = role == NexusRole.retail ? NexusColors.retailAccentText : role.accent;
    return InkWell(
      onTap: () => context.go(role.defaultRoute),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: role.accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(color: role.accent, width: 1.6),
              ),
              child: Center(
                child: Text(
                  role.label.substring(0, 1),
                  style: NexusTextStyles.cardTitle(color: fg),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(role.label, style: NexusTextStyles.cardTitle()),
                  Text(
                    role.subtitle,
                    style: NexusTextStyles.caption(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const BentoChevronCircle(),
          ],
        ),
      ),
    );
  }
}
