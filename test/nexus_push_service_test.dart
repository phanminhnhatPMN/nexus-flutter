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
    test('allows valid public and role routes', () {
      const validRoutes = <String>[
        '/public/track',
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

    test('rejects null, empty, external, traversal, auth, and unknown routes', () {
      const invalidRoutes = <String?>[
        null,
        '',
        '   ',
        'http://evil.com',
        '//evil.com',
        r'\\evil.com',
        '/auth/login',
        '/auth/register',
        '/public',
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
        'Next: Tech-Lead reviews survey & pricing',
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
}
