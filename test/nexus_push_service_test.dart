import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_nexus_service/core/data/mock_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/network/secure_cookie_storage.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_service.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_token_coordinator.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

class _TrackingPushMockRepository extends MockNexusRepository {
  final List<String> events = <String>[];
  int registerCalls = 0;
  int unregisterCalls = 0;
  bool throwOnUnregister = false;

  @override
  Future<void> registerPushToken(
    String token, {
    String platform = 'android',
  }) async {
    registerCalls++;
    events.add('register:$token');
    await super.registerPushToken(token, platform: platform);
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    unregisterCalls++;
    events.add('unregister:$token');
    if (throwOnUnregister) {
      throw const NexusApiException(500, 'Simulated push unregister failure');
    }
    await super.unregisterPushToken(token);
  }

  @override
  Future<SessionState> fetchSession() async {
    events.add('fetchSession');
    return super.fetchSession();
  }

  @override
  Future<void> changeCustomerPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    events.add('changePassword');
    await super.changeCustomerPassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  Future<StaffProfileModel> updateStaffProfile({
    required String displayName,
  }) async {
    events.add('updateStaffProfile:$displayName');
    return super.updateStaffProfile(displayName: displayName);
  }

  @override
  Future<void> changeStaffPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    events.add('changeStaffPassword');
    await super.changeStaffPassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  @override
  Future<SessionState> logout() async {
    events.add('logout');
    return super.logout();
  }
}

Future<void> _flushPushQueue() async {
  await Future<void>.delayed(const Duration(milliseconds: 10));
}

void main() {
  group('NexusPushService.sanitizeRoute', () {
    test('allows valid authenticated role routes', () {
      const validRoutes = <String>[
        '/customer/orders',
        '/retail/orders',
        '/technical/survey',
        '/techlead/review',
        '/billing/confirmations',
        '/admin/overview',
      ];

      for (final route in validRoutes) {
        expect(NexusPushService.sanitizeRoute(route), route);
      }
      expect(
        NexusPushService.sanitizeRoute('  /customer/orders  '),
        '/customer/orders',
      );
      expect(
        NexusPushService.sanitizeRoute('/customer/billing'),
        '/customer/bills',
      );
      expect(
        NexusPushService.sanitizeRoute('/customer/billing/invoices'),
        '/customer/bills/invoices',
      );
      expect(
        NexusPushService.sanitizeRoute('  /customer/billing  '),
        '/customer/bills',
      );
    });

    test('rejects null, empty, external, traversal, auth, removed public routes, and unknown routes', () {
      const invalidRoutes = <String?>[
        null,
        '',
        '   ',
        'http://evil.com',
        '//evil.com',
        r'\\evil.com',
        '/auth/login',
        '/public',
        '/public/home',
        '/public/plans',
        '/public/plans?type=B',
        '/public/track',
        '/public/track?q=B0000000001',
        '/public/track/order',
        '/customer/../auth/login',
        '/customer/%2e%2e/auth/login',
        '/customer/billing/../admin',
        '/unknown',
      ];

      for (final route in invalidRoutes) {
        expect(
          NexusPushService.sanitizeRoute(route),
          isNull,
          reason: 'Expected sanitizeRoute($route) to return null',
        );
      }
    });
  });

  group('NexusPushService.roleTopicFor', () {
    test('maps staff roles to canonical FCM topics and returns null for public/customer', () {
      expect(NexusPushService.roleTopicFor(NexusRole.public), isNull);
      expect(NexusPushService.roleTopicFor(NexusRole.customer), isNull);
      expect(
        NexusPushService.roleTopicFor(NexusRole.retail),
        'nexus_role_retail',
      );
      expect(
        NexusPushService.roleTopicFor(NexusRole.technical),
        'nexus_role_technical',
      );
      expect(
        NexusPushService.roleTopicFor(NexusRole.techLead),
        'nexus_role_techlead',
      );
      expect(
        NexusPushService.roleTopicFor(NexusRole.billing),
        'nexus_role_billing',
      );
      expect(
        NexusPushService.roleTopicFor(NexusRole.admin),
        'nexus_role_admin',
      );
    });
  });

  group('Workflow tariffs, progress helpers & connection search', () {
    test('computeExtraCableFee prorates at \$0.10/m with banker rounding', () {
      expect(computeExtraCableFee(-5), 0.0);
      expect(computeExtraCableFee(0), 0.0);
      expect(computeExtraCableFee(10), 1.0);
      expect(computeExtraCableFee(13), 1.3);
      expect(computeExtraCableFee(12.5), 1.25);
      expect(computeNexusServiceTax(1.3), 0.16);
    });

    test('resolveOrderWorkflowStepIndex and Progress handle Feasible and inactive statuses', () {
      expect(resolveOrderWorkflowStepIndex('Pending'), 0);
      expect(resolveOrderWorkflowStepIndex('Feasible'), 3);
      expect(resolveOrderWorkflowStepIndex('TemporarilyInactive'), 7);
      expect(resolveOrderWorkflowStepIndex('PermanentlyInactive'), 7);
      expect(resolveOrderWorkflowStepIndex('Cancelled'), -1);

      expect(resolveOrderWorkflowProgress('Pending'), closeTo(1 / 8, 1e-6));
      expect(resolveOrderWorkflowProgress('Feasible'), 0.5);
      expect(resolveOrderWorkflowProgress('Active'), 1.0);
      expect(resolveOrderWorkflowProgress('TemporarilyInactive'), 1.0);
      expect(resolveOrderWorkflowProgress('PermanentlyInactive'), 1.0);
    });

    test('MockNexusRepository.listConnections searches across orderCode, cityCode, planName, and status', () async {
      final repo = MockNexusRepository();

      final byOrder = await repo.listConnections(query: 'B0000000001');
      expect(byOrder.map((c) => c.accountId), ['B101000000000001']);

      final byCity = await repo.listConnections(query: '102');
      expect(byCity.map((c) => c.accountId), ['D102000000000009']);

      final byPlan = await repo.listConnections(query: 'Dial-Up 60 Hours');
      expect(byPlan.map((c) => c.accountId), ['D102000000000009']);

      final byStatus = await repo.listConnections(status: 'PermanentlyInactive');
      expect(byStatus.map((c) => c.accountId), ['T103000000000004']);

      final allBlank = await repo.listConnections(status: 'ALL', query: '   ');
      expect(allBlank, hasLength(3));
    });

    test('formatting helpers format lines, quantities, and timestamps cleanly', () {
      expect(formatLineCount(0), '0 lines');
      expect(formatLineCount(1), '1 line');
      expect(formatLineCount(2), '2 lines');
      expect(formatLineCount(10), '10 lines');

      expect(formatQuantity(0), '0');
      expect(formatQuantity(13.0), '13');
      expect(formatQuantity(13.5), '13.5');
      expect(formatQuantity(13.25), '13.25');
      expect(formatQuantity(double.nan), '0');

      expect(formatLocalTimestamp(null), '—');
      expect(formatLocalTimestamp('   '), '—');
      expect(
        formatLocalTimestamp('2026-12-07T09:30:00Z'),
        matches(RegExp(r'^[A-Z][a-z]{2} \d{1,2}, \d{2}:\d{2}$')),
      );
      expect(
        formatLocalTimestamp('2026-11-20 14:05 UTC'),
        matches(RegExp(r'^[A-Z][a-z]{2} \d{1,2}, \d{2}:\d{2}$')),
      );
      expect(formatLocalTimestamp('unparsed-label'), 'unparsed-label');
    });

    test('orderWorkflowStageLabel and orderWorkflowNextCue cover workflow stages', () {
      expect(orderWorkflowStageLabel('Pending'), 'Pending Deposit');
      expect(orderWorkflowStageLabel('RejectedForResurvey'), 'Re-Survey Needed');
      expect(orderWorkflowStageLabel('RejectedForRework'), 'Rework Needed');
      expect(orderWorkflowStageLabel('Active'), 'Active');
      expect(
        orderWorkflowStageLabel('TemporarilyInactive'),
        'Temporarily Inactive',
      );
      expect(orderWorkflowStageLabel('PermanentlyInactive'), 'Closed');

      expect(
        orderWorkflowNextCue('Pending'),
        'Next: Retail collects advance deposit',
      );
      expect(
        orderWorkflowNextCue('PendingInitialBilling'),
        'Next: Billing verifies deposit',
      );
      expect(
        orderWorkflowNextCue('SurveyPending'),
        'Next: Technical completes site survey',
      );
      expect(
        orderWorkflowNextCue('SurveySubmitted'),
        'Next: Tech-Lead reviews site survey',
      );
      expect(
        orderWorkflowNextCue('PendingFinalBilling'),
        'Next: Retail collects extra fee & Billing verifies',
      );
      expect(
        orderWorkflowNextCue('ReadyForInstallation'),
        'Next: Technical completes installation',
      );
      expect(
        orderWorkflowNextCue('InstallationSubmitted'),
        'Next: Tech-Lead activates service',
      );
      expect(
        orderWorkflowNextCue('TemporarilyInactive'),
        'Suspended · Tech-Lead can reactivate connection',
      );
      expect(
        orderWorkflowNextCue('Cancelled'),
        'Order cancelled · Billing handles deposit refund',
      );
      expect(NexusRole.customer.subtitle, isNot(contains('CUS-000001')));
    });

    test('NexusColors.buttonFill and readableAccent darken low-contrast role accents', () {
      expect(
        NexusColors.buttonFill(NexusColors.retailAccent),
        NexusColors.retailButtonBg,
      );
      expect(
        NexusColors.buttonFill(NexusColors.technicalAccent),
        NexusColors.technicalButtonBg,
      );
      expect(
        NexusColors.buttonFill(NexusColors.publicAccent),
        NexusColors.publicAccent,
      );

      expect(
        NexusColors.readableAccent(NexusColors.retailAccent),
        NexusColors.retailAccentText,
      );
      expect(
        NexusColors.readableAccent(NexusColors.technicalAccent),
        NexusColors.technicalButtonBg,
      );
      expect(
        NexusColors.readableAccent(NexusColors.billingAccent),
        NexusColors.billingAccent,
      );
    });
  });

  group('NexusPushTokenCoordinator & session pre-logout cleanup', () {
    test('registers token, deduplicates repeat syncSession, rotates token, and reassigns on account switch', () async {
      final repo = _TrackingPushMockRepository();
      final tokenNotifier = ValueNotifier<String?>('fcm-unit-token-2026-0001');
      final coordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: tokenNotifier,
      );

      final custSession = await repo.login('customer.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(custSession);
      coordinator.syncSession(custSession);
      coordinator.syncSession(custSession);
      await _flushPushQueue();

      expect(repo.registerCalls, 1);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0001'),
        'Customer:customer.demo',
      );

      // Token rotation automatically registers the new FCM token
      tokenNotifier.value = 'fcm-unit-token-2026-0002';
      await _flushPushQueue();

      expect(repo.registerCalls, 2);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0002'),
        'Customer:customer.demo',
      );

      // Shared-device switch reassigns token ownership to the newly signed-in user
      final billingSession =
          await repo.login('billing.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(billingSession);
      await _flushPushQueue();

      expect(repo.registerCalls, 3);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0002'),
        'Billing:billing.demo',
      );

      coordinator.dispose();
      tokenNotifier.dispose();
    });

    test('NexusSessionController.logout unregisters token before repository.logout and survives unregister errors', () async {
      final repo = _TrackingPushMockRepository();
      final tokenNotifier = ValueNotifier<String?>('fcm-unit-token-2026-0003');
      final controller = NexusSessionController(repository: repo);
      final coordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: tokenNotifier,
      );
      controller.onBeforeLogout = coordinator.unregisterCurrent;

      await controller.login('customer.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(controller.session);
      await _flushPushQueue();
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0003'),
        'Customer:customer.demo',
      );

      await controller.logout();
      expect(controller.isAuthenticated, isFalse);
      expect(repo.unregisterCalls, 1);
      expect(repo.pushTokenOwner('fcm-unit-token-2026-0003'), isNull);
      final unregIdx = repo.events.indexOf('unregister:fcm-unit-token-2026-0003');
      final logoutIdx = repo.events.indexOf('logout');
      expect(unregIdx, greaterThanOrEqualTo(0));
      expect(logoutIdx, greaterThan(unregIdx));

      // Failing unregisterPushToken must not block logout
      repo.throwOnUnregister = true;
      await controller.login('billing.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(controller.session);
      await _flushPushQueue();

      await controller.logout();
      expect(controller.isAuthenticated, isFalse);
      expect(repo.unregisterCalls, 2);
      expect(repo.events.where((e) => e == 'logout'), hasLength(2));

      coordinator.dispose();
      controller.dispose();
      tokenNotifier.dispose();
    });

    test('forceReregister clears dedup cache and restores device token after server-side wipe', () async {
      final repo = _TrackingPushMockRepository();
      final tokenNotifier = ValueNotifier<String?>('fcm-unit-token-2026-0004');
      final coordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: tokenNotifier,
      );

      final custSession = await repo.login('customer.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(custSession);
      await _flushPushQueue();
      expect(repo.registerCalls, 1);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0004'),
        'Customer:customer.demo',
      );

      // Repeat syncSession is deduplicated.
      coordinator.syncSession(custSession);
      await _flushPushQueue();
      expect(repo.registerCalls, 1);

      // Password change wipes tokens on server; forceReregister restores active device token.
      await repo.changeCustomerPassword(
        currentPassword: 'Nexus-Demo-2026!',
        newPassword: 'Updated-Customer-2026!',
      );
      expect(repo.pushTokenOwner('fcm-unit-token-2026-0004'), isNull);

      await coordinator.forceReregister(custSession);
      expect(repo.registerCalls, 2);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0004'),
        'Customer:customer.demo',
      );

      coordinator.dispose();
      tokenNotifier.dispose();
    });

    test('NexusSessionController.changeCustomerPassword runs repository -> refreshSession -> onAfterPasswordChanged in order and survives hook errors', () async {
      final repo = _TrackingPushMockRepository();
      final tokenNotifier = ValueNotifier<String?>('fcm-unit-token-2026-0005');
      final controller = NexusSessionController(repository: repo);
      final coordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: tokenNotifier,
      );
      controller.onAfterPasswordChanged = coordinator.forceReregister;

      await controller.login('customer.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(controller.session);
      await _flushPushQueue();
      expect(repo.registerCalls, 1);

      repo.events.clear();
      final versionBefore = controller.dataVersion;

      await controller.changeCustomerPassword(
        currentPassword: 'Nexus-Demo-2026!',
        newPassword: 'Strong-Customer-2026!',
      );

      expect(
        repo.events,
        ['changePassword', 'fetchSession', 'register:fcm-unit-token-2026-0005'],
      );
      expect(controller.dataVersion, versionBefore + 1);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0005'),
        'Customer:customer.demo',
      );

      // Failing post-password-change hook must not fail password change.
      controller.onAfterPasswordChanged = (_) => Future<void>.error(
        StateError('Simulated push token re-register failure'),
      );
      await controller.changeCustomerPassword(
        currentPassword: 'Strong-Customer-2026!',
        newPassword: 'Strong-Customer-2027!',
      );
      expect(controller.dataVersion, versionBefore + 2);

      coordinator.dispose();
      controller.dispose();
      tokenNotifier.dispose();
    });

    test('NexusSessionController.updateStaffProfile and changeStaffPassword sync session, hooks, and token re-registration', () async {
      final repo = _TrackingPushMockRepository();
      final tokenNotifier = ValueNotifier<String?>('fcm-unit-token-2026-0006');
      final controller = NexusSessionController(repository: repo);
      final coordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: tokenNotifier,
      );
      controller.onAfterPasswordChanged = coordinator.forceReregister;

      await controller.login('retail.demo', 'Nexus-Demo-2026!');
      coordinator.syncSession(controller.session);
      await _flushPushQueue();
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0006'),
        'Retail:retail.demo',
      );

      final initialProfile = await repo.getStaffProfile();
      expect(initialProfile.username, 'retail.demo');
      expect(initialProfile.retailShopId, 1);
      expect(initialProfile.retailShopCode, 'HN-01');
      expect(initialProfile.retailShopCityCode, '101');

      repo.events.clear();
      final vBeforeProfile = controller.dataVersion;
      final updatedProfile = await controller.updateStaffProfile(
        displayName: 'Retail Lead Hanoi',
      );
      expect(updatedProfile.displayName, 'Retail Lead Hanoi');
      expect(controller.session.displayName, 'Retail Lead Hanoi');
      expect(controller.dataVersion, vBeforeProfile + 1);
      expect(
        repo.events,
        ['updateStaffProfile:Retail Lead Hanoi', 'fetchSession'],
      );

      repo.events.clear();
      final vBeforePass = controller.dataVersion;
      await controller.changeStaffPassword(
        currentPassword: 'Nexus-Demo-2026!',
        newPassword: 'Strong-Staff-Pass-2026!',
      );
      expect(
        repo.events,
        [
          'changeStaffPassword',
          'fetchSession',
          'register:fcm-unit-token-2026-0006',
        ],
      );
      expect(controller.dataVersion, vBeforePass + 1);
      expect(
        repo.pushTokenOwner('fcm-unit-token-2026-0006'),
        'Retail:retail.demo',
      );

      // Re-login enforces the updated staff password.
      await controller.logout();
      await expectLater(
        () => controller.login('retail.demo', 'Nexus-Demo-2026!'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      final relogged =
          await controller.login('retail.demo', 'Strong-Staff-Pass-2026!');
      expect(relogged.isAuthenticated, isTrue);
      expect(relogged.displayName, 'Retail Lead Hanoi');

      coordinator.dispose();
      controller.dispose();
      tokenNotifier.dispose();
    });
  });

  group('Dec 21 parity: lifecycle requests, full-balance billing, walk-in orders & JSON models', () {
    test('parses PublicEquipmentModel.inStock, OrderModel.hasFeedback, StaffProfileModel, ConnectionLifecycleRequestModel, and PayPal models', () {
      final equipOut = PublicEquipmentModel.fromJson({
        'id': 3,
        'name': 'Enterprise Rack Router',
        'description': '1U router',
        'replacementPrice': 340.0,
        'inStock': false,
      });
      expect(equipOut.inStock, isFalse);

      final equipDefault = PublicEquipmentModel.fromJson({
        'id': 1,
        'name': 'Fiber ONT',
        'description': 'ONT',
        'replacementPrice': 120.0,
      });
      expect(equipDefault.inStock, isTrue);

      final order = NexusJsonMappers.orderFromJson({
        'code': 'B0000000099',
        'requestId': 99,
        'status': 'Connected',
        'createdAt': '2026-12-20T10:00:00Z',
        'hasFeedback': true,
        'request': {
          'customerId': 1,
          'customerName': 'Tran Minh B',
          'customerPhone': '+84912345678',
          'planName': 'BB Basic',
          'type': 'B',
          'cityCode': '101',
          'address': 'Hanoi',
          'price': 225.0,
          'connectionCount': 1,
        },
      });
      expect(order.hasFeedback, isTrue);
      expect(order.copyWith(hasFeedback: false).hasFeedback, isFalse);

      final staff = StaffProfileModel.fromJson({
        'id': 2,
        'username': 'retail.demo',
        'displayName': 'Retail Outlet #101',
        'role': 'Retail',
        'active': true,
        'retailShopId': 1,
        'retailShopCode': 'HN-01',
        'retailShopName': 'Hanoi Ba Dinh Shop',
        'retailShopCityCode': '101',
      });
      expect(staff.retailShopCode, 'HN-01');
      expect(staff.retailShopCityCode, '101');

      final lifecycle = ConnectionLifecycleRequestModel.fromJson({
        'id': 15,
        'connectionId': 1,
        'accountId': 'B101000000000001',
        'customerName': 'Tran Minh B',
        'customerPhone': '+84912345678',
        'serviceType': 'B',
        'planName': 'BB Basic',
        'currentConnectionStatus': 'Active',
        'action': 'Suspend',
        'reason': 'Maintenance',
        'status': 'Pending',
        'requestedAt': '2026-12-20T08:00:00Z',
        'requestedById': 3,
        'requestedByName': 'Field Ops',
        'requestedByRole': 'Technical',
      });
      expect(lifecycle.id, 15);
      expect(lifecycle.action, 'Suspend');
      expect(lifecycle.requestedByRole, 'Technical');

      final ppOrder = PayPalOrderModel.fromJson({
        'payPalOrderId': 'PAYPALORD12345',
        'approveUrl': 'https://www.sandbox.paypal.com/checkoutnow?token=PAYPALORD12345',
        'accountId': 'B101000000000001',
        'invoiceId': 202,
        'invoiceNumber': 'INV-2026-1201',
        'amount': 2525.40,
        'currency': 'USD',
      });
      expect(ppOrder.payPalOrderId, 'PAYPALORD12345');
      expect(ppOrder.amount, 2525.40);

      final ppCapture = PayPalCaptureModel.fromJson({
        'payPalOrderId': 'PAYPALORD12345',
        'captureId': 'CAP123456',
        'payerEmail': 'buyer@example.com',
        'amountPaid': 2525.40,
        'currency': 'USD',
        'billing': {
          'accountId': 'B101000000000001',
          'orderId': 'B0000000001',
          'customerName': 'Tran Minh B',
          'planName': 'BB Basic',
          'status': 'Paid',
          'totalAmount': 2525.40,
          'paidAmount': 2525.40,
          'dueAmount': 0.0,
        },
      });
      expect(ppCapture.captureId, 'CAP123456');
      expect(ppCapture.billing.invoiceStatus, 'Paid');

      expect(friendlyChannelLabel('CustomerPortal'), 'Online Payment');
      expect(friendlyChannelLabel('PayPal'), 'PayPal');
      expect(friendlyMethodLabel('PayPal'), 'PayPal');
    });

    test('MockNexusRepository enforces TechLead-only direct lifecycle, lifecycle request workflow, and auto-resolution', () async {
      final repo = MockNexusRepository();
      final seeded = await repo.listLifecycleRequests();
      expect(seeded.any((r) => r.status == 'Pending'), isTrue);

      // Technical cannot suspend/reactivate/terminate directly (403).
      await repo.login('technical.demo', 'Nexus-Demo-2026!');
      await expectLater(
        () => repo.suspendConnection('B101000000000001', reason: 'Direct try'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
      await expectLater(
        () => repo.reactivateConnection('D102000000000009'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
      await expectLater(
        () => repo.terminateConnection('D102000000000009'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Connection 1 already has seeded pending request -> duplicate returns 409.
      await expectLater(
        () => repo.submitLifecycleRequest(
          connectionId: 1,
          action: 'Suspend',
          reason: 'Duplicate request',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // Technical submits Reactivate request on suspended connection 2.
      final reactReq = await repo.submitLifecycleRequest(
        connectionId: 2,
        action: 'Reactivate',
        reason: 'Customer settled balance',
      );
      expect(reactReq.status, 'Pending');
      expect(reactReq.action, 'Reactivate');

      // Technical cannot approve (403).
      await expectLater(
        () => repo.approveLifecycleRequest(reactReq.id),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // TechLead approves seeded Suspend request 701 -> connection 1 becomes TemporarilyInactive.
      await repo.login('techlead.demo', 'Nexus-Demo-2026!');
      final approved = await repo.approveLifecycleRequest(
        701,
        note: 'Approved suspend',
      );
      expect(approved.status, 'Approved');
      expect(approved.currentConnectionStatus, 'TemporarilyInactive');

      // TechLead directly reactivates connection 2 -> auto-resolves pending request reactReq.
      final reactivated = await repo.reactivateConnection('D102000000000009');
      expect(reactivated.status, 'Active');
      final afterDirect = await repo.listLifecycleRequests(connectionId: 2);
      final resolvedReq = afterDirect.firstWhere((r) => r.id == reactReq.id);
      expect(resolvedReq.status, 'Approved');

      // Admin can reject a pending request cleanly.
      await repo.login('technical.demo', 'Nexus-Demo-2026!');
      final termReq = await repo.submitLifecycleRequest(
        connectionId: 2,
        action: 'Terminate',
        reason: 'Requested closure',
      );
      await repo.login('admin.demo', 'Nexus-Demo-2026!');
      final rejected = await repo.rejectLifecycleRequest(
        termReq.id,
        note: 'Hold pending confirmation',
      );
      expect(rejected.status, 'Rejected');
      expect(rejected.reviewNote, 'Hold pending confirmation');
    });

    test('MockNexusRepository enforces full-payment-only billing, PayPal checkout, walk-in orders, deletePendingRequest, unique Individual phone, and equipment lock', () async {
      final repo = MockNexusRepository();

      // Full-payment-only billing rejects partial payment with 400.
      await repo.login('customer.demo', 'Nexus-Demo-2026!');
      final bills = await repo.listCustomerBilling();
      final unpaid = bills.firstWhere((b) => b.accountId == 'B101000000000001');
      expect(unpaid.invoiceStatus, 'Unpaid');
      expect(unpaid.currentDue, greaterThan(100));

      await expectLater(
        () => repo.payCustomerInvoice(unpaid.accountId, amount: 100.0),
        throwsA(
          isA<NexusApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having(
                (e) => e.message,
                'message',
                'Invoices must be paid in full. Partial payments are not supported.',
              ),
        ),
      );

      final paidFull = await repo.payCustomerInvoice(
        unpaid.accountId,
        amount: unpaid.currentDue,
        reference: 'PP-UNIT-001',
      );
      expect(paidFull.invoiceStatus, 'Paid');
      expect(paidFull.currentDue, 0.0);
      expect(paidFull.payments.first.method, 'PayPal');

      // PayPal create + capture settles second unpaid account cleanly.
      final ppOrder = await repo.createPayPalOrder('D102000000000009');
      expect(ppOrder.payPalOrderId, isNotEmpty);
      final ppCapture = await repo.capturePayPalOrder(
        'D102000000000009',
        payPalOrderId: ppOrder.payPalOrderId,
      );
      expect(ppCapture.billing.invoiceStatus, 'Paid');
      expect(ppCapture.billing.currentDue, 0.0);

      // Walk-in atomic createWalkInOrder + deletePendingRequest + Individual unique phone.
      await repo.login('retail.demo', 'Nexus-Demo-2026!');
      final beforePendingCount = (await repo.listPendingRequests()).length;
      final walkIn = await repo.createWalkInOrder(
        customerId: 1,
        planId: 1,
        hasNexusLandline: false,
        connectionCount: 2,
        requestedProductId: 1,
      );
      expect(walkIn.status, 'Pending');
      expect(walkIn.requestedProductId, 1);
      expect((await repo.listPendingRequests()).length, beforePendingCount);

      final tempReq = await repo.createRequest(
        customerId: 1,
        planId: 1,
        hasNexusLandline: false,
      );
      await repo.deletePendingRequest(tempReq.id);
      expect(
        (await repo.listPendingRequests()).any((r) => r.id == tempReq.id),
        isFalse,
      );

      // Individual unique phone returns 409; Corporate duplicate phone is allowed.
      await expectLater(
        () => repo.createCustomer(
          name: 'Duplicate Individual',
          phone: '+84905112233', // matches seeded Individual CUS-000003
          address: '10 Main St',
          cityCode: '103',
          customerType: 'Individual',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
      final corpSamePhone = await repo.createCustomer(
        name: 'Corporate Branch',
        phone: '+84905112233',
        address: '12 Main St',
        cityCode: '103',
        customerType: 'Corporate',
      );
      expect(corpSamePhone.customerType, 'Corporate');

      // Self-service updateCustomerProfile preserves existing customerType read-only.
      await repo.login('customer.demo', 'Nexus-Demo-2026!');
      final beforeProfile = await repo.getCustomerProfile();
      final afterProfile = await repo.updateCustomerProfile(
        name: beforeProfile.name,
        phone: beforeProfile.phone,
        address: beforeProfile.address,
        cityCode: beforeProfile.cityCode,
        customerType: 'Individual',
      );
      expect(afterProfile.customerType, beforeProfile.customerType);

      // Equipment lock in survey & installation reports.
      await repo.login('technical.demo', 'Nexus-Demo-2026!');
      await expectLater(
        () => repo.submitSurveyReport(
          'D0000000007', // requestedProductId == 2
          distanceMeters: 25,
          distanceOk: true,
          serverAvailable: true,
          landlineFeasible: true,
          recommendedProductId: 1,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.submitInstallationReport(
          'B0000000011', // requestedProductId == 1, connectionCount == 1
          assignedProductId: 2,
          equipmentQuantity: 1,
          signalTestPassed: true,
          customerRepresentative: 'Tran Minh B',
          customerAccepted: true,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.submitInstallationReport(
          'B0000000011',
          assignedProductId: 1,
          equipmentQuantity: 2,
          signalTestPassed: true,
          customerRepresentative: 'Tran Minh B',
          customerAccepted: true,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
    });
  });

  group('Customer portal login provisioning, reset policy & JSON parsing', () {
    test('parses portal fields on CustomerModel and CustomerPortalLoginModel', () {
      final customer = NexusJsonMappers.customerFromJson({
        'id': 42,
        'code': 'CUS-000042',
        'name': 'Tran Thu Ha',
        'phone': '+84912223344',
        'address': '12 Tran Hung Dao, Hanoi',
        'cityCode': '101',
        'email': 'ha.tran@example.com',
        'customerType': 'Individual',
        'status': 'ACTIVE',
        'portalUsername': 'tran.thu.ha',
        'portalPasswordChangedByUser': true,
        'temporaryPassword': 'Temp#Password99',
      });
      expect(customer.portalUsername, 'tran.thu.ha');
      expect(customer.portalPasswordChangedByUser, isTrue);
      expect(customer.temporaryPassword, 'Temp#Password99');

      final login = CustomerPortalLoginModel.fromJson({
        'customerId': 42,
        'customerCode': 'CUS-000042',
        'username': 'tran.thu.ha',
        'temporaryPassword': 'Temp#Password99',
      });
      expect(login.customerId, 42);
      expect(login.customerCode, 'CUS-000042');
      expect(login.username, 'tran.thu.ha');
      expect(login.temporaryPassword, 'Temp#Password99');
    });

    test('MockNexusRepository covers portal login creation, provisioning, Retail vs Admin reset policy, and password change', () async {
      final repo = MockNexusRepository();
      final seeded = await repo.listCustomers();
      final cus1 = seeded.firstWhere((c) => c.code == 'CUS-000001');
      final cus2 = seeded.firstWhere((c) => c.code == 'CUS-000002');
      final cus3 = seeded.firstWhere((c) => c.code == 'CUS-000003');
      final cus4 = seeded.firstWhere((c) => c.code == 'CUS-000004');
      expect(cus1.portalUsername, 'customer.demo');
      expect(cus1.portalPasswordChangedByUser, isTrue);
      expect(cus2.portalUsername, isNotNull);
      expect(cus2.portalPasswordChangedByUser, isFalse);
      expect(cus3.portalUsername, isNull);
      expect(cus4.status, 'SUSPENDED');

      // createCustomer(createPortalLogin: true) issues one-time password and folds Vietnamese diacritics.
      await repo.login('retail.demo', 'Nexus-Demo-2026!');
      final created = await repo.createCustomer(
        name: 'Nguyễn Văn Đức',
        phone: '+84988776655',
        address: '10 Phan Dinh Phung, Hanoi',
        cityCode: '101',
        createPortalLogin: true,
      );
      expect(created.portalUsername, 'nguyen.van.duc');
      expect(created.portalPasswordChangedByUser, isFalse);
      expect(created.temporaryPassword, isNotNull);
      expect(created.temporaryPassword!.length, 14);

      final listedAfterCreate = await repo.listCustomers(query: created.code);
      expect(listedAfterCreate.single.portalUsername, 'nguyen.van.duc');
      expect(listedAfterCreate.single.temporaryPassword, isNull);

      // Suspended + createPortalLogin throws 409.
      await expectLater(
        () => repo.createCustomer(
          name: 'Suspended Co',
          phone: '+84988000000',
          address: '1 Main St',
          cityCode: '101',
          status: 'SUSPENDED',
          createPortalLogin: true,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // Provisioning on customer without login succeeds; duplicate or suspended fails with 409.
      final provisioned = await repo.provisionCustomerPortalLogin(cus3.id);
      expect(provisioned.customerId, cus3.id);
      expect(provisioned.username, isNotEmpty);
      expect(provisioned.temporaryPassword.length, 14);

      await expectLater(
        () => repo.provisionCustomerPortalLogin(cus3.id),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
      await expectLater(
        () => repo.provisionCustomerPortalLogin(cus4.id),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // Retail can reset while portalPasswordChangedByUser == false, but gets 403 when true.
      final retailReset = await repo.resetCustomerPortalPassword(cus2.id);
      expect(retailReset.username, cus2.portalUsername);
      expect(retailReset.temporaryPassword.length, 14);

      await expectLater(
        () => repo.resetCustomerPortalPassword(cus1.id),
        throwsA(
          isA<NexusApiException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having(
                (e) => e.message,
                'message',
                'This customer has already set their own password. Only an Admin can reset it.',
              ),
        ),
      );

      // Admin can always reset even after customer changed password, flipping flag back to false.
      await repo.login('admin.demo', 'Nexus-Demo-2026!');
      final adminReset = await repo.resetCustomerPortalPassword(cus1.id);
      expect(adminReset.username, 'customer.demo');
      final refreshedCus1 =
          (await repo.listCustomers(query: 'CUS-000001')).single;
      expect(refreshedCus1.portalPasswordChangedByUser, isFalse);

      // Customer logs in with Admin's temp password and changes it to a custom password.
      await repo.login('customer.demo', adminReset.temporaryPassword);
      await expectLater(
        () => repo.changeCustomerPassword(
          currentPassword: 'wrong-password',
          newPassword: 'ValidNewPassword-2026!',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.changeCustomerPassword(
          currentPassword: adminReset.temporaryPassword,
          newPassword: 'short',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.changeCustomerPassword(
          currentPassword: adminReset.temporaryPassword,
          newPassword: adminReset.temporaryPassword,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await repo.changeCustomerPassword(
        currentPassword: adminReset.temporaryPassword,
        newPassword: 'Custom-Customer-Pass-2026!',
      );
      final updatedCus1 =
          (await repo.listCustomers(query: 'CUS-000001')).single;
      expect(updatedCus1.portalPasswordChangedByUser, isTrue);
    });
  });

  group('SecureCookieStorage & PersistCookieJar session persistence', () {
    test('persists Nexus.Session session cookies across jar restarts and clears on deleteAll', () async {
      final storage = SecureCookieStorage();
      final uri = Uri.parse('http://127.0.0.1:5168/api/login');
      final firstJar = PersistCookieJar(
        persistSession: true,
        ignoreExpires: false,
        storage: storage,
      );

      final sessionCookie = Cookie('Nexus.Session', 'encrypted-ticket-payload')
        ..httpOnly = true
        ..path = '/';
      await firstJar.saveFromResponse(uri, [sessionCookie]);

      // Simulate app kill + cold restart with a brand-new PersistCookieJar over the same storage.
      final restartedJar = PersistCookieJar(
        persistSession: true,
        ignoreExpires: false,
        storage: storage,
      );
      final restored = await restartedJar.loadForRequest(
        Uri.parse('http://127.0.0.1:5168/api/session'),
      );
      expect(restored.any((c) => c.name == 'Nexus.Session'), isTrue);
      expect(
        restored.firstWhere((c) => c.name == 'Nexus.Session').value,
        'encrypted-ticket-payload',
      );

      // Explicit sign-out / 401 wipes persisted cookies completely.
      await restartedJar.deleteAll();
      final afterLogoutJar = PersistCookieJar(
        persistSession: true,
        ignoreExpires: false,
        storage: storage,
      );
      final emptyCookies = await afterLogoutJar.loadForRequest(
        Uri.parse('http://127.0.0.1:5168/api/session'),
      );
      expect(emptyCookies, isEmpty);
    });
  });

  group('Web-parity core helpers, model getters & MockNexusRepository contracts', () {
    test('computeBillableExtraCableMeters applies 100m free allowance cleanly', () {
      expect(computeBillableExtraCableMeters(-10), 0.0);
      expect(computeBillableExtraCableMeters(0), 0.0);
      expect(computeBillableExtraCableMeters(100), 0.0);
      expect(computeBillableExtraCableMeters(113), 13.0);
      expect(computeBillableExtraCableMeters(100.5), 0.5);
      expect(computeBillableExtraCableMeters(double.nan), 0.0);
      expect(computeBillableExtraCableMeters(double.infinity), 0.0);
    });

    test('formatPlanCycleSuffix maps billing validity cycles to canonical suffixes', () {
      expect(formatPlanCycleSuffix(1), '/mo');
      expect(formatPlanCycleSuffix(3), '/3 mo');
      expect(formatPlanCycleSuffix(6), '/6 mo');
      expect(formatPlanCycleSuffix(12), '/yr');
      expect(formatPlanCycleSuffix(2), '/cycle');
      expect(formatPlanCycleSuffix(null), '/cycle');
    });

    test('stripPricingFromNote strips currency/rate fragments while keeping field notes', () {
      expect(stripPricingFromNote(''), '');
      expect(
        stripPricingFromNote('Auto-calculated at \$1.00 / 10m (\$0.10/m)'),
        '',
      );
      expect(
        stripPricingFromNote('Over 100 m free allowance (\$0.10/m)'),
        'Over 100 m free allowance',
      );
      expect(
        stripPricingFromNote('Extra drop cable · \$1.30 - outdoor UV'),
        'Extra drop cable - outdoor UV',
      );
      expect(
        stripPricingFromNote('UV-jacketed single mode'),
        'UV-jacketed single mode',
      );
    });

    test('EquipmentModel.isLowStock uses < 10 threshold (9 -> true, 10 -> false)', () {
      const low = EquipmentModel(
        id: 1,
        name: 'ONT X2',
        description: 'Optical terminal',
        quantityInStock: 9,
        replacementPrice: 120,
        allocatedCount: 4,
        serviceType: ServiceType.broadband,
      );
      const healthy = EquipmentModel(
        id: 2,
        name: 'ONT X2',
        description: 'Optical terminal',
        quantityInStock: 10,
        replacementPrice: 120,
        allocatedCount: 4,
        serviceType: ServiceType.broadband,
      );
      expect(low.isLowStock, isTrue);
      expect(healthy.isLowStock, isFalse);
    });

    test('BillingAccountModel.isOverdue parses ISO-8601 and UTC labels and respects payability', () {
      BillingAccountModel makeAccount({
        required String invoiceStatus,
        required double currentDue,
        required int? latestInvoiceId,
        required String? dueDate,
      }) =>
          BillingAccountModel(
            accountId: 'B101000000000001',
            orderCode: 'B0000000001',
            customerName: 'Tran Minh B',
            customerCode: 'CUS-000001',
            planName: 'BB Basic',
            type: ServiceType.broadband,
            cityCode: '101',
            connectionCount: 1,
            connectionStatus: 'Active',
            invoiceStatus: invoiceStatus,
            currentTotal: 252.54,
            currentPaid: invoiceStatus == 'Paid' ? 252.54 : 0.0,
            currentDue: currentDue,
            depositHeld: 500.0,
            refundStatus: 'Held',
            latestInvoiceId: latestInvoiceId,
            dueDate: dueDate,
            invoices: const [],
            payments: const [],
          );

      final pastIso = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 3))
          .toIso8601String();
      final futureIso = DateTime.now()
          .toUtc()
          .add(const Duration(days: 10))
          .toIso8601String();

      expect(
        makeAccount(
          invoiceStatus: 'Unpaid',
          currentDue: 252.54,
          latestInvoiceId: 202,
          dueDate: pastIso,
        ).isOverdue,
        isTrue,
      );
      expect(
        makeAccount(
          invoiceStatus: 'Unpaid',
          currentDue: 252.54,
          latestInvoiceId: 202,
          dueDate: '2024-05-01 00:00 UTC',
        ).isOverdue,
        isTrue,
      );
      expect(
        makeAccount(
          invoiceStatus: 'Unpaid',
          currentDue: 252.54,
          latestInvoiceId: 202,
          dueDate: futureIso,
        ).isOverdue,
        isFalse,
      );
      expect(
        makeAccount(
          invoiceStatus: 'Paid',
          currentDue: 0.0,
          latestInvoiceId: 202,
          dueDate: pastIso,
        ).isOverdue,
        isFalse,
      );
      expect(
        makeAccount(
          invoiceStatus: 'NotBilled',
          currentDue: 252.54,
          latestInvoiceId: 202,
          dueDate: pastIso,
        ).isOverdue,
        isFalse,
      );
      expect(
        makeAccount(
          invoiceStatus: 'Unpaid',
          currentDue: 252.54,
          latestInvoiceId: 202,
          dueDate: null,
        ).isOverdue,
        isFalse,
      );
    });

    test('NexusJsonMappers.depositFromJson parses deposit transactions completely', () {
      final ledger = NexusJsonMappers.depositFromJson({
        'orderId': 'T0000000004',
        'accountId': 'T103000000000004',
        'customerName': 'Nguyen Lan Anh',
        'connectionCount': 2,
        'orderStatus': 'Connected',
        'connectionStatus': 'PermanentlyInactive',
        'grossAmount': 500.0,
        'discountPercent': 0,
        'requiredAmount': 500.0,
        'collectedAmount': 500.0,
        'refundedAmount': 200.0,
        'remainingToCollect': 0.0,
        'refundableAmount': 300.0,
        'status': 'RefundPending',
        'transactions': [
          {
            'id': 11,
            'operationId': 'DEPCOL-01',
            'kind': 'Collection',
            'amount': 500.0,
            'reference': 'DEP-RCP-0004',
            'method': 'Cash',
            'actor': 'billing.demo',
            'at': '2026-08-12T09:30:00Z',
            'note': 'Initial deposit',
            'collectedAfter': 500.0,
            'refundedAfter': 0.0,
            'retailShopId': 1,
          },
          {
            'id': 12,
            'operationId': 'DEPREF-01',
            'kind': 'Refund',
            'amount': 200.0,
            'reference': 'REF-0004',
            'method': 'BankTransfer',
            'actor': 'billing.demo',
            'at': '2026-12-01T14:00:00Z',
            'note': 'Partial disbursement',
            'collectedAfter': 500.0,
            'refundedAfter': 200.0,
            'sourceInvoiceId': 190,
          },
        ],
      });

      expect(ledger.orderCode, 'T0000000004');
      expect(ledger.refundableAmount, 300.0);
      expect(ledger.transactions, hasLength(2));
      expect(ledger.transactions[0].kind, 'Collection');
      expect(ledger.transactions[0].amount, 500.0);
      expect(ledger.transactions[0].reference, 'DEP-RCP-0004');
      expect(ledger.transactions[0].method, 'Cash');
      expect(ledger.transactions[0].actor, 'billing.demo');
      expect(ledger.transactions[0].retailShopId, 1);
      expect(ledger.transactions[0].collectedAfter, 500.0);
      expect(ledger.transactions[1].kind, 'Refund');
      expect(ledger.transactions[1].amount, 200.0);
      expect(ledger.transactions[1].method, 'BankTransfer');
      expect(ledger.transactions[1].refundedAfter, 200.0);
      expect(ledger.transactions[1].sourceInvoiceId, 190);
      expect(ledger.lastUpdated, '2026-12-01 14:00 UTC');
    });

    test('MockNexusRepository supports approvePlanChange, rejectPlanChange, submitOrderFeedback, and reversePayment', () async {
      final repo = MockNexusRepository();

      // 1. approvePlanChange & rejectPlanChange enforce role, state & connection checks.
      await repo.login('retail.demo', 'Nexus-Demo-2026!');
      await expectLater(
        () => repo.approvePlanChange(301),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );
      await expectLater(
        () => repo.rejectPlanChange(302, reviewNote: 'Unauthorized'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      await repo.login('admin.demo', 'Nexus-Demo-2026!');
      // Suspended connection (#302 -> D102000000000009) cannot be approved (409).
      await expectLater(
        () => repo.approvePlanChange(302),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      final approvedPlan = await repo.approvePlanChange(
        301,
        reviewNote: 'Approved SLA upgrade',
      );
      expect(approvedPlan.status, 'Approved');
      expect(approvedPlan.reviewedByName, isNotNull);
      expect(approvedPlan.reviewedAt, isNotNull);
      final updatedConns = await repo.listConnections(query: 'B101000000000001');
      expect(updatedConns.single.planName, 'BB Pro Quarterly');
      await expectLater(
        () => repo.approvePlanChange(301),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      final rejectedPlan = await repo.rejectPlanChange(
        302,
        reviewNote: 'Reactivate line before plan upgrade',
      );
      expect(rejectedPlan.status, 'Rejected');
      expect(rejectedPlan.note, 'Reactivate line before plan upgrade');
      expect(rejectedPlan.reviewedByName, isNotNull);
      await expectLater(
        () => repo.rejectPlanChange(302),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // 2. submitOrderFeedback validates rating/comment/status and records feedback.
      await repo.login('retail.demo', 'Nexus-Demo-2026!');
      await expectLater(
        () => repo.submitOrderFeedback('B0000000001', rating: 0, comment: 'Bad'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.submitOrderFeedback('B0000000001', rating: 5, comment: '   '),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      await expectLater(
        () => repo.submitOrderFeedback(
          'B0000000004',
          rating: 5,
          comment: 'Pending order cannot be rated',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
      final feedback = await repo.submitOrderFeedback(
        'B0000000001',
        rating: 4,
        comment: 'Counter follow-up confirmed stable fiber speed.',
      );
      expect(feedback.rating, 4);
      expect(
        feedback.comment,
        'Counter follow-up confirmed stable fiber speed.',
      );

      // 3. reversePayment enforces role, reason, latest-invoice guard & restores due balance.
      await expectLater(
        () => repo.reversePayment(2, reason: 'Retail cannot reverse'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      await repo.login('billing.demo', 'Nexus-Demo-2026!');
      await expectLater(
        () => repo.reversePayment(2, reason: '   '),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );
      // Payment #1 belongs to prior invoice INV-2026-1101, not latest INV-2026-1201 -> 409.
      await expectLater(
        () => repo.reversePayment(1, reason: 'Prior cycle payment'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
      // Payment #2 belongs to latest invoice INV-2026-1008 on T103000000000004 -> succeeds.
      final reversedAcc = await repo.reversePayment(
        2,
        reason: 'Bounced settlement cheque',
      );
      expect(reversedAcc.invoiceStatus, 'Unpaid');
      expect(reversedAcc.currentPaid, 0.0);
      expect(reversedAcc.currentDue, 101.02);
      final reversedPay = reversedAcc.payments.firstWhere((p) => p.id == 2);
      expect(reversedPay.isReversed, isTrue);
      expect(reversedPay.reversalReason, 'Bounced settlement cheque');
      await expectLater(
        () => repo.reversePayment(2, reason: 'Already reversed'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
    });
  });
}
