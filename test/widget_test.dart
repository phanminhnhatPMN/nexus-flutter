import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_nexus_service/core/router/app_router.dart';
import 'package:app_nexus_service/main.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Animated splash plays and transitions to Public Home cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/splash');
    await tester.pumpWidget(const NexusApp());
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Nexus'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pumpAndSettle();

    expect(find.text('Quick Track'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Public Home renders cleanly at 390x844 phone viewport',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/public/home');
    await tester.pumpWidget(const NexusApp());
    await tester.pumpAndSettle();

    expect(find.text('Nexus'), findsOneWidget);
    expect(find.text('Quick Track'), findsOneWidget);
    expect(find.text('Broadband'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Public Plans and Track tabs navigate and render cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/public/home');
    await tester.pumpWidget(const NexusApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Plans').last);
    await tester.pumpAndSettle();
    expect(find.text('BB Basic'), findsOneWidget);

    await tester.tap(find.text('Track').last);
    await tester.pumpAndSettle();
    expect(find.text('PROVISIONING STAGES'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('All 5 role portals render without overflow or exceptions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const NexusApp());
    await tester.pumpAndSettle();

    const allShellRoutes = [
      '/public/home',
      '/public/plans',
      '/public/track',
      '/public/account',
      '/auth/login',
      '/auth/register',
      '/customer/overview',
      '/customer/orders',
      '/customer/bills',
      '/customer/profile',
      '/retail/customers',
      '/retail/orders',
      '/retail/collections',
      '/retail/profile',
      '/technical/feasibility',
      '/technical/activation',
      '/technical/lifecycle',
      '/technical/profile',
      '/billing/accounts',
      '/billing/deposits',
      '/billing/profile',
      '/admin/overview',
      '/admin/catalog',
      '/admin/directory',
      '/admin/profile',
    ];

    for (final route in allShellRoutes) {
      appRouter.go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    // Verify specific key labels on Customer Bills and Admin Executive
    appRouter.go('/customer/bills');
    await tester.pumpAndSettle();
    expect(find.text('Bills'), findsAtLeastNWidgets(1));
    expect(find.text('Pay Now'), findsNWidgets(2));

    appRouter.go('/admin/overview');
    await tester.pumpAndSettle();
    expect(find.text('Executive'), findsOneWidget);
    expect(find.text('LOW STOCK ALERTS'), findsOneWidget);
  });
}
