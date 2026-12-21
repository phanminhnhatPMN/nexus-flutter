import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_nexus_service/core/data/mock_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_notification_controller.dart';
import 'package:app_nexus_service/main.dart';

class _StreamingMockRepository extends MockNexusRepository {
  _StreamingMockRepository({super.initialSession});

  StreamController<RoleNotificationModel>? streamController;
  CancelToken? lastCancelToken;
  bool failMarkRead = false;
  int listCallCount = 0;

  @override
  Future<NotificationFeedModel> listNotifications({int limit = 50}) {
    listCallCount++;
    return super.listNotifications(limit: limit);
  }

  @override
  Future<void> markNotificationRead(String id) async {
    if (failMarkRead) {
      throw const NexusApiException(500, 'Simulated write error');
    }
    return super.markNotificationRead(id);
  }

  @override
  Stream<RoleNotificationModel>? openNotificationStream({
    required CancelToken cancelToken,
    void Function()? onOpen,
  }) {
    lastCancelToken = cancelToken;
    streamController = StreamController<RoleNotificationModel>();
    scheduleMicrotask(() => onOpen?.call());
    return streamController!.stream;
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('parseSseByteStream', () {
    test('parses notification frames, skips comments, and handles split UTF-8', () async {
      final full = utf8.encode(
        'retry: 5000\n: connected\n\n'
        'id: 42\nevent: notification\ndata: {"id":42,"title":"Cọc đã duyệt"}\n\n'
        ': ping\n\n'
        'data: line1\ndata: line2\n\n',
      );
      final controller = StreamController<List<int>>();
      final eventsFuture = parseSseByteStream(controller.stream).toList();
      // Split aggressively inside multi-byte UTF-8 sequence.
      for (var i = 0; i < full.length; i += 7) {
        final end = (i + 7 > full.length) ? full.length : i + 7;
        controller.add(full.sublist(i, end));
      }
      await controller.close();
      final events = await eventsFuture;

      expect(events, hasLength(2));
      expect(events[0].event, 'notification');
      expect(events[0].data, '{"id":42,"title":"Cọc đã duyệt"}');
      expect(events[1].event, 'message');
      expect(events[1].data, 'line1\nline2');
    });
  });

  group('formatRelativeTimestamp', () {
    test('formats recent deltas and falls back cleanly for older timestamps', () {
      final now = DateTime.utc(2026, 12, 11, 14, 0, 0);
      expect(
        formatRelativeTimestamp('2026-12-11T13:59:30Z', now: now),
        'Just now',
      );
      expect(
        formatRelativeTimestamp('2026-12-11T13:48:00Z', now: now),
        '12m ago',
      );
      expect(
        formatRelativeTimestamp('2026-12-11T11:00:00Z', now: now),
        '3h ago',
      );
      expect(
        formatRelativeTimestamp('2026-12-09T14:00:00Z', now: now),
        '2d ago',
      );
      expect(
        formatRelativeTimestamp('2026-11-20T09:30:00Z', now: now),
        isNot('—'),
      );
    });
  });

  group('mapNotificationRouteToMobile', () {
    test('maps backend web routes across all 6 roles to mobile shell routes', () {
      expect(
        mapNotificationRouteToMobile('/customer/billing', NexusRole.customer),
        '/customer/bills',
      );
      expect(
        mapNotificationRouteToMobile('/customer/orders', NexusRole.customer),
        '/customer/orders',
      );
      expect(
        mapNotificationRouteToMobile('/customer/support', NexusRole.customer),
        '/customer/overview',
      );
      expect(
        mapNotificationRouteToMobile('/retail/requests', NexusRole.retail),
        '/retail/orders',
      );
      expect(
        mapNotificationRouteToMobile('/retail/billing', NexusRole.retail),
        '/retail/collections',
      );
      expect(
        mapNotificationRouteToMobile(
          '/technical/assessments/B0000000002',
          NexusRole.technical,
        ),
        '/technical/survey',
      );
      expect(
        mapNotificationRouteToMobile(
          '/technical/connections',
          NexusRole.technical,
          title: 'Ready for Installation',
        ),
        '/technical/install',
      );
      expect(
        mapNotificationRouteToMobile(
          '/technical/connections',
          NexusRole.technical,
          title: 'Installation Rework Required',
        ),
        '/technical/install',
      );
      expect(
        mapNotificationRouteToMobile(
          '/technical/connections',
          NexusRole.technical,
          title: 'Connection Suspended',
        ),
        '/technical/lifecycle',
      );
      expect(
        mapNotificationRouteToMobile('/tech-lead/surveys', NexusRole.techLead),
        '/techlead/review',
      );
      expect(
        mapNotificationRouteToMobile(
          '/tech-lead/activations',
          NexusRole.techLead,
        ),
        '/techlead/activate',
      );
      expect(
        mapNotificationRouteToMobile(
          '/tech-lead/plan-changes',
          NexusRole.techLead,
        ),
        '/techlead/lifecycle',
      );
      expect(
        mapNotificationRouteToMobile(
          '/tech-lead/lifecycle',
          NexusRole.techLead,
        ),
        '/techlead/lifecycle',
      );
      expect(
        mapNotificationRouteToMobile(
          '/billing/confirmations',
          NexusRole.billing,
        ),
        '/billing/confirmations',
      );
      expect(
        mapNotificationRouteToMobile('/admin/plan-changes', NexusRole.admin),
        '/admin/catalog?tab=plan-changes',
      );
      expect(
        mapNotificationRouteToMobile(
          '/admin/lifecycle-requests',
          NexusRole.admin,
        ),
        '/admin/catalog?tab=lifecycle',
      );
      expect(
        mapNotificationRouteToMobile('/admin/customers', NexusRole.admin),
        '/admin/directory',
      );
      expect(
        mapNotificationRouteToMobile('/admin/purchases', NexusRole.admin),
        '/admin/catalog',
      );
    });

    test('rejects cross-role, public, traversal, backslash, and external URLs', () {
      expect(
        mapNotificationRouteToMobile(
          '/billing/confirmations',
          NexusRole.customer,
        ),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile('/customer/orders', NexusRole.public),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile(
          '/customer/../billing/accounts',
          NexusRole.customer,
        ),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile(
          '/customer/%2e%2e/billing/accounts',
          NexusRole.customer,
        ),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile(r'\evil.com', NexusRole.admin),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile(
          'https://evil.com/billing/accounts',
          NexusRole.billing,
        ),
        isNull,
      );
      expect(
        mapNotificationRouteToMobile('//evil.com/admin', NexusRole.admin),
        isNull,
      );
    });
  });

  group('NexusNotificationController', () {
    const billingSession = SessionState(
      csrfToken: 'csrf',
      username: 'billing.demo',
      displayName: 'Accounts Officer',
      role: 'Billing',
    );

    test('loads feed, streams & deduplicates live notifications, rolls back failed markRead, and clears on logout', () async {
      final repo = _StreamingMockRepository(initialSession: billingSession);
      final incoming = <RoleNotificationModel>[];
      final controller = NexusNotificationController(
        repository: repo,
        onIncoming: incoming.add,
      );

      controller.syncSession(billingSession);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(controller.hasLoaded, isTrue);
      expect(controller.items, hasLength(1));
      expect(controller.unreadCount, 1);

      const liveItem = RoleNotificationModel(
        id: '999',
        role: 'Billing',
        title: 'Extra Fee to Confirm',
        body: 'Order B0000000009 payment awaiting verification.',
        createdAt: '2026-12-11T13:59:00Z',
        isRead: false,
        route: '/billing/confirmations',
        orderCode: 'B0000000009',
      );
      // Wrong-role item should be ignored.
      repo.streamController!.add(
        const RoleNotificationModel(
          id: '998',
          role: 'Admin',
          title: 'Low Equipment Stock',
          body: 'Should not leak to Billing.',
          createdAt: '2026-12-11T13:59:00Z',
          isRead: false,
        ),
      );
      repo.streamController!.add(liveItem);
      repo.streamController!.add(liveItem); // duplicate
      await Future<void>.delayed(Duration.zero);

      expect(controller.items.map((e) => e.id), ['999', '501']);
      expect(controller.unreadCount, 2);
      expect(incoming.map((e) => e.id), ['999']);

      // Simulate markRead failure -> optimistic update rolls back via resync.
      repo.failMarkRead = true;
      final beforeCalls = repo.listCallCount;
      await controller.markRead(controller.items.last);
      expect(repo.listCallCount, greaterThan(beforeCalls));
      expect(controller.unreadCount, 1);

      // Mark all read succeeds.
      repo.failMarkRead = false;
      await controller.markAllRead();
      expect(controller.unreadCount, 0);
      expect(controller.items.every((e) => e.isRead), isTrue);

      // Logout tears down SSE stream and wipes cached notifications.
      final activeToken = repo.lastCancelToken!;
      controller.syncSession(SessionState.anonymous);
      expect(activeToken.isCancelled, isTrue);
      expect(controller.items, isEmpty);
      expect(controller.unreadCount, 0);

      await repo.streamController!.close();
      controller.dispose();
    });

    test('does not schedule reconnect loop on 404 from older backend', () async {
      final repo = _StreamingMockRepository(initialSession: billingSession);
      final controller = NexusNotificationController(repository: repo);

      controller.syncSession(billingSession);
      await Future<void>.delayed(Duration.zero);
      repo.streamController!.addError(
        const NexusApiException(404, 'Not found'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repo.lastCancelToken?.isCancelled, isTrue);

      await repo.streamController!.close();
      controller.dispose();
    });

    test('handleAppResumed resyncs feed and replaces active SSE stream', () async {
      final repo = _StreamingMockRepository(initialSession: billingSession);
      final controller = NexusNotificationController(repository: repo);

      controller.syncSession(billingSession);
      await Future<void>.delayed(Duration.zero);
      final firstToken = repo.lastCancelToken!;
      final firstStream = repo.streamController!;
      final beforeCalls = repo.listCallCount;

      controller.handleAppResumed();
      await Future<void>.delayed(Duration.zero);

      expect(firstToken.isCancelled, isTrue);
      expect(repo.lastCancelToken, isNot(same(firstToken)));
      expect(repo.listCallCount, greaterThan(beforeCalls));

      await firstStream.close();
      await repo.streamController!.close();
      controller.dispose();
    });
  });

  group('RoleNotificationBell widget integration', () {
    testWidgets('hidden for Public visitors, interactive with route mapping for Customer and clean beside Retail + New Order at 390x844', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockNexusRepository();
      await tester.pumpWidget(
        NexusApp(
          repository: repo,
          initialLocation: '/auth/login',
          enablePushNotifications: false,
        ),
      );
      await tester.pumpAndSettle();

      // Hidden when anonymous on the Login root screen.
      expect(find.byIcon(CupertinoIcons.bell), findsNothing);
      expect(find.byIcon(CupertinoIcons.bell_fill), findsNothing);

      // Sign in as Customer directly from the Quick Demo tile.
      await tester.tap(find.text('Customer'));
      await tester.pumpAndSettle();

      // Bell renders with unread badge `1`.
      expect(find.byIcon(CupertinoIcons.bell_fill), findsOneWidget);
      await tester.tap(find.byIcon(CupertinoIcons.bell_fill));
      await tester.pumpAndSettle();

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('New Invoice Issued'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      // Tap unread notification -> maps `/customer/billing` to `/customer/bills` & clears unread.
      await tester.tap(find.text('New Invoice Issued'));
      await tester.pumpAndSettle();

      expect(find.text('Monthly invoices & online payments'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.bell), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.bell_fill), findsNothing);

      // Sign out straight back to Login, then switch to Retail Orders (has trailing `+ New Order` pill alongside Bell + Avatar).
      await tester.tap(find.byTooltip('Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retail'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Orders').last);
      await tester.pumpAndSettle();

      expect(find.text('New Order'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.bell_fill), findsOneWidget);
      await tester.tap(find.byIcon(CupertinoIcons.bell_fill));
      await tester.pumpAndSettle();
      expect(find.text('Extra Charge Approved'), findsOneWidget);
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(find.text('All caught up'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
