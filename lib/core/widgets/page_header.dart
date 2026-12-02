import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/demo_role_switcher_sheet.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Clean Apple iOS large-title page header with role ring avatar opening Quick Demo Switch.
class NexusPageHeader extends StatelessWidget {
  const NexusPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.role,
    this.eyebrow,
    this.showBrandMark = false,
    this.trailingAction,
  });

  final String title;
  final String subtitle;
  final NexusRole role;
  final String? eyebrow;
  final bool showBrandMark;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (showBrandMark) ...[
                      const NexusBrandMark(size: 32),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        title,
                        style: NexusTextStyles.largeTitle().copyWith(fontSize: 28),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: NexusTextStyles.caption(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (trailingAction != null) ...[
            trailingAction!,
            const SizedBox(width: 8),
          ],
          _RoleAvatarRingButton(role: role),
        ],
      ),
    );
  }
}

class _RoleAvatarRingButton extends StatelessWidget {
  const _RoleAvatarRingButton({required this.role});

  final NexusRole role;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Quick Demo Switch',
      child: InkWell(
        onTap: () => showDemoRoleSwitcher(context, currentRole: role),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: role.accent, width: 2.0),
            color: NexusColors.surface,
          ),
          child: CircleAvatar(
            backgroundColor: role.accent.withValues(alpha: 0.12),
            child: Icon(
              role == NexusRole.public
                  ? CupertinoIcons.arrow_2_circlepath
                  : CupertinoIcons.person_fill,
              size: 17,
              color: role == NexusRole.retail
                  ? NexusColors.retailAccentText
                  : role.accent,
            ),
          ),
        ),
      ),
    );
  }
}
