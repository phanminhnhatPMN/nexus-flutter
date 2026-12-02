import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Opens a 1-tap Quick Demo Switcher across Public and all 5 role portals.
Future<void> showDemoRoleSwitcher(
  BuildContext context, {
  required NexusRole currentRole,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Quick Demo Switch',
    subtitle: 'Jump to Public or any of the 5 Nexus roles (Password: Nexus-Demo-2026!)',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final role in NexusRole.values) ...[
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            borderColor:
                role == currentRole ? role.accent : NexusColors.hairline,
            backgroundColor: role == currentRole
                ? role.accent.withValues(alpha: 0.06)
                : NexusColors.surface,
            onTap: () {
              Navigator.of(context).pop();
              context.go(role.defaultRoute);
            },
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: role.accent.withValues(alpha: 0.14),
                    border: Border.all(color: role.accent, width: 1.6),
                  ),
                  child: Icon(
                    _roleIcon(role),
                    size: 19,
                    color: role.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(role.label, style: NexusTextStyles.cardTitle()),
                          Text(
                            role.demoUsername,
                            style: NexusTextStyles.monoCode(
                              fontSize: 11.5,
                              color: NexusColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        role.subtitle,
                        style: NexusTextStyles.caption(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (role == currentRole)
                  Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    color: role.accent,
                    size: 20,
                  )
                else
                  const BentoChevronCircle(),
              ],
            ),
          ),
          if (role != NexusRole.values.last) const SizedBox(height: 10),
        ],
      ],
    ),
  );
}

IconData _roleIcon(NexusRole role) => switch (role) {
  NexusRole.public => CupertinoIcons.globe,
  NexusRole.customer => CupertinoIcons.person_crop_circle,
  NexusRole.retail => CupertinoIcons.bag,
  NexusRole.technical => CupertinoIcons.wrench,
  NexusRole.billing => CupertinoIcons.creditcard,
  NexusRole.admin => CupertinoIcons.slider_horizontal_3,
};
