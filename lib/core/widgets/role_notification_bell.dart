import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/state/nexus_notification_controller.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';

/// Header bell trigger showing unread count badge and opening the role notification inbox.
class RoleNotificationBell extends StatelessWidget {
  const RoleNotificationBell({
    super.key,
    required this.role,
  });

  final NexusRole role;

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.notificationsOf(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final unread = controller.unreadCount;
        final badgeText = unread > 99 ? '99+' : '$unread';
        final tooltip = unread > 0
            ? 'Notifications ($unread unread)'
            : 'Notifications';
        final accent = NexusColors.readableAccent(role.accent);

        return Tooltip(
          message: tooltip,
          child: Semantics(
            button: true,
            label: tooltip,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: NexusColors.surface,
                    border: Border.all(
                      color: unread > 0
                          ? role.accent.withValues(alpha: 0.35)
                          : NexusColors.borderSubtle,
                      width: 1,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: NexusColors.shadowContact,
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                      BoxShadow(
                        color: NexusColors.shadowAmbient,
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        if (!controller.hasLoaded && !controller.isLoading) {
                          unawaited(controller.refresh());
                        }
                        showRoleNotificationsSheet(
                          context,
                          role: role,
                          controller: controller,
                        );
                      },
                      child: Icon(
                        unread > 0
                            ? CupertinoIcons.bell_fill
                            : CupertinoIcons.bell,
                        size: 20,
                        color: unread > 0 ? accent : NexusColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                if (unread > 0)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: IgnorePointer(
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 19,
                          minHeight: 19,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: NexusColors.dangerText,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: NexusColors.canvas,
                            width: 1.8,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          badgeText,
                          style: NexusTextStyles.caption(color: Colors.white)
                              .copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Opens the Apple Light Bento bottom sheet listing role-scoped notifications.
Future<void> showRoleNotificationsSheet(
  BuildContext context, {
  required NexusRole role,
  required NexusNotificationController controller,
}) {
  final router = GoRouter.maybeOf(context);
  return showNexusBottomSheet<void>(
    context,
    title: 'Notifications',
    subtitle: '${role.label} inbox · Updates appear live',
    child: _RoleNotificationsSheetBody(
      role: role,
      controller: controller,
      router: router,
    ),
  );
}

class _RoleNotificationsSheetBody extends StatelessWidget {
  const _RoleNotificationsSheetBody({
    required this.role,
    required this.controller,
    required this.router,
  });

  final NexusRole role;
  final NexusNotificationController controller;
  final GoRouter? router;

  String _emptyDescription(NexusRole role) => switch (role) {
        NexusRole.admin =>
          'Low stock alerts, plan changes, and support notices will appear here.',
        NexusRole.retail =>
          'Approved extra fees, payment returns, and order updates will appear here.',
        NexusRole.technical =>
          'Survey assignments, re-survey notes, and installation dispatches will appear here.',
        NexusRole.techLead =>
          'Completed site surveys and installations waiting for review will appear here.',
        NexusRole.billing =>
          'Payment confirmations, online payments, and refund tasks will appear here.',
        NexusRole.customer =>
          'Updates on your orders, installations, and invoices will appear here.',
        NexusRole.public => 'Sign in to view notifications.',
      };

  void _handleSelect(BuildContext sheetContext, RoleNotificationModel item) {
    HapticFeedback.selectionClick();
    unawaited(controller.markRead(item));
    final target = mapNotificationRouteToMobile(
      item.route,
      role,
      title: item.title,
    );
    Navigator.of(sheetContext).pop();
    if (target != null && router != null) {
      router!.go(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = NexusColors.readableAccent(role.accent);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.items;
        final unread = controller.unreadCount;
        final isLoading = controller.isLoading;
        final hasLoaded = controller.hasLoaded;
        final error = controller.error;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    unread > 0 ? '$unread unread' : 'All caught up',
                    style: NexusTextStyles.caption(
                      color: unread > 0 ? accent : NexusColors.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (unread > 0)
                  TextButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      unawaited(controller.markAllRead());
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: accent,
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: NexusTextStyles.caption(color: accent)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Mark all read'),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Refresh notifications',
                  onPressed: isLoading ? null : () => unawaited(controller.refresh()),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(38, 36),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: isLoading && hasLoaded
                      ? const CupertinoActivityIndicator(radius: 8)
                      : const Icon(
                          CupertinoIcons.refresh,
                          size: 17,
                          color: NexusColors.textSecondary,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isLoading && !hasLoaded)
              const BentoLoadingCard()
            else if (error != null && items.isEmpty)
              BentoErrorCard(
                title: 'Could not load notifications',
                message: error,
                onRetry: () => unawaited(controller.refresh()),
              )
            else if (items.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.bell_slash,
                iconColor: accent,
                iconBackground: role.accent.withValues(alpha: 0.12),
                title: 'No notifications yet',
                subtitle: _emptyDescription(role),
              )
            else ...[
              if (error != null) ...[
                BentoErrorCard(
                  title: 'Refresh failed',
                  message: error,
                  onRetry: () => unawaited(controller.refresh()),
                ),
                const SizedBox(height: 10),
              ],
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      _NotificationRow(
                        item: items[i],
                        accent: accent,
                        hasRoute: mapNotificationRouteToMobile(
                              items[i].route,
                              role,
                              title: items[i].title,
                            ) !=
                            null,
                        onTap: () => _handleSelect(context, items[i]),
                      ),
                      if (i != items.length - 1)
                        const Divider(indent: 34, endIndent: 16),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.accent,
    required this.hasRoute,
    required this.onTap,
  });

  final RoleNotificationModel item;
  final Color accent;
  final bool hasRoute;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = !item.isRead;
    return Material(
      color: unread ? accent.withValues(alpha: 0.045) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: unread ? accent : NexusColors.hairline,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: NexusTextStyles.bodyMedium().copyWith(
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.body,
                      style: NexusTextStyles.caption(
                        color: NexusColors.textSecondary,
                      ).copyWith(fontWeight: FontWeight.w400),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.orderCode != null &&
                            item.orderCode!.trim().isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: NexusColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.orderCode!,
                              style: NexusTextStyles.monoCode(
                                fontSize: 11,
                                color: NexusColors.textPrimary,
                              ),
                            ),
                          ),
                        Text(
                          formatRelativeTimestamp(item.createdAt),
                          style: NexusTextStyles.caption(
                            color: NexusColors.textTertiary,
                          ).copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (hasRoute) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: BentoChevronCircle(size: 22),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
