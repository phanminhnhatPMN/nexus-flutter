import 'package:flutter_test/flutter_test.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_service.dart';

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
    });

    test('rejects null, empty, external, auth, and unknown routes', () {
      const invalidRoutes = <String?>[
        null,
        '',
        '   ',
        'http://evil.com',
        '//evil.com',
        '/auth/login',
        '/unknown',
      ];

      for (final route in invalidRoutes) {
        expect(NexusPushService.sanitizeRoute(route), isNull);
      }
    });
  });
}
