import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/demo_role_switcher_sheet.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/role_notification_bell.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Clean Apple iOS large-title page header with role ring avatar opening Account / Profile hub.
class NexusPageHeader extends StatelessWidget {
  const NexusPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.role,
    this.showBrandMark = false,
    this.trailingAction,
  });

  final String title;
  final String subtitle;
  final NexusRole role;
  final bool showBrandMark;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final session = NexusScope.of(context).session;
    final effectiveRole =
        session.isAuthenticated ? session.nexusRole : NexusRole.public;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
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
                        style: NexusTextStyles.largeTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: NexusTextStyles.caption().copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (trailingAction != null) ...[
            trailingAction!,
            const SizedBox(width: 6),
          ],
          if (session.isAuthenticated) ...[
            RoleNotificationBell(role: effectiveRole),
            const SizedBox(width: 6),
          ],
          _RoleAvatarRingButton(
            role: effectiveRole,
            displayName: session.isAuthenticated
                ? (session.displayName ?? session.username)
                : null,
          ),
        ],
      ),
    );
  }
}

class _RoleAvatarRingButton extends StatelessWidget {
  const _RoleAvatarRingButton({
    required this.role,
    this.displayName,
  });

  final NexusRole role;
  final String? displayName;

  @override
  Widget build(BuildContext context) {
    final trimmed = displayName?.trim() ?? '';
    final initial = trimmed.isNotEmpty ? trimmed[0].toUpperCase() : null;
    final readableColor = NexusColors.readableAccent(role.accent);

    return Tooltip(
      message: 'Account',
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: role.accent, width: 2.0),
          color: NexusColors.surface,
          boxShadow: [
            BoxShadow(
              color: role.accent.withValues(alpha: 0.16),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showDemoRoleSwitcher(context, currentRole: role),
            child: Padding(
              padding: const EdgeInsets.all(2.5),
              child: CircleAvatar(
                backgroundColor: role.accent.withValues(alpha: 0.12),
                child: initial != null
                    ? Text(
                        initial,
                        style: NexusTextStyles.bodyMedium(color: readableColor)
                            .copyWith(fontWeight: FontWeight.w700),
                      )
                    : Icon(
                        CupertinoIcons.person_fill,
                        size: 17,
                        color: readableColor,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
