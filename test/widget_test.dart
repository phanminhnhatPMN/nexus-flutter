import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_nexus_service/core/data/mock_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/splash/nexus_splash_screen.dart';
import 'package:app_nexus_service/main.dart';

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

GoRouter _routerOf(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Navigator).first));

Future<void> _signInAndSettle(
  WidgetTester tester,
  String username,
) async {
  final ctx = tester.element(find.byType(Navigator).first);
  await NexusScope.read(ctx).login(username, 'Nexus-Demo-2026!');
  await tester.pumpAndSettle();
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tap(find.byIcon(CupertinoIcons.xmark).last);
  await tester.pumpAndSettle();
}
Future<void> _scrollIntoView(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(
    tester.element(finder.first),
    alignment: 0.3,
  );
  await tester.pumpAndSettle();
}

class _FailingConfirmMockRepository extends MockNexusRepository {
  bool _failOnce = true;

  @override
  Future<OrderModel> confirmRequest(int requestId) async {
    if (_failOnce) {
      _failOnce = false;
      throw const NexusApiException(500, 'Simulated confirm failure');
    }
    return super.confirmRequest(requestId);
  }
}

class _ActiveLandlineMockRepository extends MockNexusRepository {
  @override
  Future<List<BillingAccountModel>> listBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) async {
    return const [
      BillingAccountModel(
        accountId: 'T101000000000099',
        orderCode: 'T0000000099',
        customerName: 'Tran Minh B',
        customerCode: 'CUS-000001',
        planName: 'Landline STD Monthly',
        type: ServiceType.landline,
        cityCode: '101',
        connectionCount: 1,
        connectionStatus: 'Active',
        invoiceStatus: 'Paid',
        currentTotal: 140.30,
        currentPaid: 140.30,
        currentDue: 0.00,
        depositHeld: 250.00,
        refundStatus: 'Held',
        invoices: [],
        payments: [],
      ),
    ];
  }
}

class _EmptyRequestsMockRepository extends MockNexusRepository {
  @override
  Future<List<ServiceRequestModel>> listPendingRequests() async => const [];
}

class _CustomCustomerCodeMockRepository extends MockNexusRepository {
  @override
  Future<SessionState> login(String username, String password) async {
    final base = await super.login(username, password);
    return SessionState(
      csrfToken: base.csrfToken,
      username: base.username,
      displayName: base.displayName,
      role: base.role,
      customerId: base.customerId,
      customerCode: 'CUS-000099',
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Animated splash plays and transitions to Public Home cleanly',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await tester.pumpWidget(
      NexusApp(
        repository: MockNexusRepository(),
        initialLocation: '/splash',
      ),
    );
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

  testWidgets('Auth and role redirect guards protect all role routes',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await tester.pumpWidget(
      NexusApp(
        repository: MockNexusRepository(),
        initialLocation: '/admin/overview',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign In'), findsOneWidget);

    await tester.tap(find.text('Customer'));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsWidgets);

    _routerOf(tester).go('/admin/overview');
    await tester.pumpAndSettle();
    expect(find.text('Active Accounts'), findsNothing);
    expect(find.text('LOW STOCK ALERTS'), findsNothing);
    expect(find.text('Overview'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Public Home, Plans, Track, Login (6 role tiles), and Register render',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await tester.pumpWidget(
      NexusApp(
        repository: MockNexusRepository(),
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nexus'), findsOneWidget);
    expect(find.text('Quick Track'), findsOneWidget);
    expect(find.text('Broadband'), findsWidgets);

    // Quick Track -> Result Sheet -> View Full 8-Step Tracker (/public/track?q=...)
    await tester.enterText(
      find.widgetWithText(TextField, 'Order ID or Account ID'),
      'B0000000001',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.arrow_right));
    await tester.pumpAndSettle();
    expect(find.text('View Full 8-Step Tracker'), findsOneWidget);
    await tester.tap(find.text('View Full 8-Step Tracker'));
    await tester.pumpAndSettle();
    expect(find.text('PROVISIONING STAGES'), findsOneWidget);
    expect(find.text('B0000000001'), findsWidgets);

    // Home category deep link -> /public/plans?type=B
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Broadband').first);
    await tester.tap(find.text('Broadband').first);
    await tester.pumpAndSettle();
    expect(find.text('BB Basic'), findsOneWidget);
    expect(find.text('Dial-Up 60 Hours'), findsNothing);
    expect(find.text('Legacy Copper 512K'), findsNothing);

    await tester.tap(find.text('BB Basic'));
    await tester.pumpAndSettle();
    expect(
      find.text('Visit a Nexus retail store to subscribe to this plan.'),
      findsOneWidget,
    );
    expect(find.text('Request in Customer Portal'), findsNothing);
    await _closeSheet(tester);

    await tester.tap(find.text('Track').last);
    await tester.pumpAndSettle();
    expect(find.text('PROVISIONING STAGES'), findsOneWidget);

    _routerOf(tester).go('/auth/login');
    await tester.pumpAndSettle();
    expect(find.text('Sign In'), findsOneWidget);
    for (final roleLabel in const [
      'Customer',
      'Retail',
      'Technical',
      'Tech-Lead',
      'Billing',
      'Admin',
    ]) {
      expect(find.text(roleLabel), findsOneWidget);
    }

    _routerOf(tester).go('/auth/register');
    await tester.pumpAndSettle();
    expect(find.text('Create Account'), findsAtLeastNWidgets(1));
    final createAccountBtn =
        find.widgetWithText(ElevatedButton, 'Create Account');
    await _scrollIntoView(tester, createAccountBtn);
    await tester.tap(createAccountBtn);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'All 6 authenticated roles, 23 routes, tabs, and sheets render cleanly with zero overflows or pending timers',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final mockRepo = MockNexusRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: mockRepo,
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    // 1. Customer shell (/customer/overview, /customer/orders, /customer/bills)
    await _signInAndSettle(tester, 'customer.demo');
    for (final route in const [
      '/customer/overview',
      '/customer/orders',
      '/customer/bills',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    // Customer Orders: confirmed requests filtered from PENDING REQUESTS; rated order shows rating
    final confirmedOrders = await mockRepo.listCustomerOrders();
    final confirmedReq = await mockRepo.createCustomerRequest(
      planId: 1,
      hasNexusLandline: true,
    );
    await mockRepo.confirmRequest(confirmedReq.id);
    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();
    expect(find.text('Request'), findsNothing);
    expect(find.text('New Service Request'), findsNothing);
    expect(confirmedOrders.any((o) => o.code == 'B0000000001'), isTrue);
    expect(find.text('#${confirmedReq.id}'), findsNothing);

    await _scrollIntoView(tester, find.text('B0000000001'));
    // Tap the plan title inside the B0000000001 card (not CopyableCodeBadge) to open OrderDetailSheet
    await tester.tap(find.text('BB Basic').last);
    await tester.pumpAndSettle();
    expect(find.text('PROVISIONING TIMELINE'), findsOneWidget);
    expect(
      find.widgetWithText(CopyableCodeBadge, 'B0000000001'),
      findsWidgets,
    );
    expect(
      find.text('Fast provisioning and stable 10-line corporate throughput.'),
      findsWidgets,
    );
    await _closeSheet(tester);

    // Customer Bills: Current Invoice, Billing History, and Record Payment sheet
    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();
    expect(find.text('Bills'), findsAtLeastNWidgets(1));
    expect(find.text('Pay Now'), findsNWidgets(2));

    await tester.tap(find.text('BB Basic (10 Lines)'));
    await tester.pumpAndSettle();
    expect(find.text('Current Invoice'), findsOneWidget);
    await tester.tap(find.text('View History'));
    await tester.pumpAndSettle();
    expect(find.text('Billing History'), findsOneWidget);
    await _closeSheet(tester);

    await _scrollIntoView(tester, find.text('Pay Now'));
    await tester.tap(find.text('Pay Now').first);
    await tester.pumpAndSettle();
    expect(find.text('Record Payment'), findsOneWidget);
    await _closeSheet(tester);

    // Customer Profile sheet: Edit Profile + Sign Out (no Switch Account / Replay)
    _routerOf(tester).go('/customer/overview');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.text('Switch Account'), findsNothing);
    expect(find.text('Replay Launch Animation'), findsNothing);

    await tester.tap(find.text('Tran Minh B').last);
    await tester.pumpAndSettle();
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    await _closeSheet(tester);

    // 2. Retail shell (/retail/customers, /retail/orders, /retail/collections)
    await _signInAndSettle(tester, 'retail.demo');
    for (final route in const [
      '/retail/customers',
      '/retail/orders',
      '/retail/collections',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    // Retail Customers: Edit Customer sheet opens & saves cleanly
    _routerOf(tester).go('/retail/customers');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tran Minh B').first);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Edit Customer'));
    await tester.tap(find.text('Edit Customer'));
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsOneWidget);
    await _scrollIntoView(tester, find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Retail Orders: Orders tab ('Pending Deposit' pill) & Requests tab + 1-step Create Order
    _routerOf(tester).go('/retail/orders');
    await tester.pumpAndSettle();
    expect(find.textContaining('Orders ('), findsOneWidget);
    expect(find.textContaining('Requests ('), findsOneWidget);
    expect(find.text('Pending Deposit'), findsWidgets);
    await tester.tap(find.textContaining('Requests (').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Order'));
    await tester.pumpAndSettle();
    expect(find.text('Create Service Order'), findsOneWidget);
    await _scrollIntoView(tester, find.text('Create Order'));
    await tester.tap(find.text('Create Order'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Orders ('), findsOneWidget);
    expect(tester.takeException(), isNull);

    _routerOf(tester).go('/retail/collections');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Deposits (').first);
    await tester.pumpAndSettle();
    expect(find.text('Collect Deposit'), findsNothing);
    await tester.tap(find.textContaining('Store Bills (').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 3. Technical shell (/technical/survey, /technical/install, /technical/lifecycle)
    await _signInAndSettle(tester, 'technical.demo');
    for (final route in const [
      '/technical/survey',
      '/technical/install',
      '/technical/lifecycle',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    _routerOf(tester).go('/technical/lifecycle');
    await tester.pumpAndSettle();
    expect(find.text('Overdue Only'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search account, order, customer, city...'),
      'B0000000001',
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('1 shown'), findsOneWidget);

    await tester.tap(find.text('Suspended').first);
    await tester.pumpAndSettle();
    expect(find.text('0 shown'), findsOneWidget);

    await tester.tap(find.byIcon(CupertinoIcons.clear_circled_solid));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Overdue Only'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    _routerOf(tester).go('/technical/survey');
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Submit Survey'));
    await tester.tap(find.text('Submit Survey').first);
    await tester.pumpAndSettle();
    expect(find.text('Site Survey'), findsOneWidget);

    final cableField = find.widgetWithText(TextField, 'e.g., 13');
    await _scrollIntoView(tester, cableField);
    await tester.enterText(cableField, '13');
    await tester.pumpAndSettle();
    expect(find.text('13 m · \$1.30'), findsOneWidget);
    expect(find.text('\$1.46'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _closeSheet(tester);

    // 4. Tech-Lead shell (/techlead/review, /techlead/activate, /techlead/lifecycle)
    await _signInAndSettle(tester, 'techlead.demo');
    for (final route in const [
      '/techlead/review',
      '/techlead/activate',
      '/techlead/lifecycle',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    _routerOf(tester).go('/techlead/lifecycle');
    await tester.pumpAndSettle();
    expect(find.text('Overdue Only'), findsOneWidget);

    _routerOf(tester).go('/techlead/review');
    await tester.pumpAndSettle();
    expect(find.text('Est. Total'), findsWidgets);
    expect(find.text('incl. 12.24% tax'), findsWidgets);
    await _scrollIntoView(tester, find.text('Review & Price'));
    await tester.tap(find.text('Review & Price').first);
    await tester.pumpAndSettle();
    expect(find.text('Review & Price'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _closeSheet(tester);

    _routerOf(tester).go('/techlead/activate');
    await tester.pumpAndSettle();
    final activateBtn = find.widgetWithText(ElevatedButton, 'Activate');
    await _scrollIntoView(tester, activateBtn);
    await tester.tap(activateBtn.first);
    await tester.pumpAndSettle();
    expect(find.text('Approve & Activate'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _closeSheet(tester);

    // 5. Billing shell (/billing/accounts, /billing/confirmations, /billing/deposits)
    await _signInAndSettle(tester, 'billing.demo');
    for (final route in const [
      '/billing/accounts',
      '/billing/confirmations',
      '/billing/deposits',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    // Billing Accounts: Record Payment shows 'Cheque' chip; Generate Bill disabled on PermanentlyInactive;
    // Broadband Generate Bill shows period pickers & hides call mins
    _routerOf(tester).go('/billing/accounts');
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsWidgets);
    await _scrollIntoView(tester, find.text('T-103-000000000004'));
    final inactiveCard = find.ancestor(
      of: find.text('T-103-000000000004'),
      matching: find.byType(BentoCard),
    );
    final inactiveGenerateBtn = tester.widget<OutlinedButton>(
      find.descendant(
        of: inactiveCard.first,
        matching: find.widgetWithText(OutlinedButton, 'Generate Bill'),
      ),
    );
    expect(inactiveGenerateBtn.onPressed, isNull);

    await _scrollIntoView(tester, find.text('Record Payment'));
    await tester.tap(find.text('Record Payment').first);
    await tester.pumpAndSettle();
    expect(find.text('Cheque'), findsOneWidget);
    await _closeSheet(tester);

    await _scrollIntoView(tester, find.text('Generate Bill'));
    await tester.tap(find.text('Generate Bill').first);
    await tester.pumpAndSettle();
    expect(find.text('Billing Period (Optional)'), findsOneWidget);
    expect(find.text('Local Mins'), findsNothing);
    expect(find.text('STD Mins'), findsNothing);
    expect(find.text('Mobile Mins'), findsNothing);
    await _closeSheet(tester);

    // MockNexusRepository.refundDeposit succeeds on RefundPending deposit (no 409)
    final refundedDeposit = await mockRepo.refundDeposit(
      'T0000000004',
      amount: 500.0,
      method: 'BankTransfer',
      reference: 'REF-T4',
      note: 'Offline refund regression check',
    );
    expect(refundedDeposit.refundedAmount, 500.0);

    _routerOf(tester).go('/billing/confirmations');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deposits').first);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Confirm Deposit'));
    await tester.tap(find.text('Confirm Deposit').first);
    await tester.pumpAndSettle();
    expect(find.text('Confirm & Post'), findsOneWidget);
    await _closeSheet(tester);
    await tester.tap(find.text('Extra Fees').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 6. Admin shell (/admin/overview, /admin/catalog, /admin/directory)
    await _signInAndSettle(tester, 'admin.demo');
    for (final route in const [
      '/admin/overview',
      '/admin/catalog',
      '/admin/directory',
    ]) {
      _routerOf(tester).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Failed on $route');
    }

    _routerOf(tester).go('/admin/overview');
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsWidgets);
    expect(find.text('Active Accounts'), findsOneWidget);
    expect(find.text('LOW STOCK ALERTS'), findsOneWidget);

    _routerOf(tester).go('/admin/catalog');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Plan Changes (').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plans & Stock').first);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Legacy Copper 512K'));
    expect(find.text('Legacy Copper 512K'), findsOneWidget);
    expect(find.text('Inactive'), findsWidgets);

    _routerOf(tester).go('/admin/directory');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Staff (').first);
    await tester.pumpAndSettle();
    expect(find.text('@customer.demo'), findsNothing);
    expect(find.text('customer.demo'), findsNothing);

    // Sign out cleanly via Profile sheet and verify Quick Track + zero pending timers
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(find.text('Quick Track'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Retail 1-step Create Order auto-confirm failure falls back to Requests with dismissible warning',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _FailingConfirmMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'retail.demo');
    _routerOf(tester).go('/retail/orders');
    await tester.pumpAndSettle();

    await tester.tap(find.text('New Order'));
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Create Order'));
    await tester.tap(find.text('Create Order'));
    await tester.pumpAndSettle();

    expect(find.text('Order awaiting confirmation'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Order awaiting confirmation'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Billing Generate Bill renders Landline call minute fields cleanly at 390x844',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _ActiveLandlineMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'billing.demo');
    _routerOf(tester).go('/billing/accounts');
    await tester.pumpAndSettle();

    await _scrollIntoView(tester, find.text('Generate Bill'));
    await tester.tap(find.text('Generate Bill').first);
    await tester.pumpAndSettle();

    expect(find.text('Local Mins'), findsOneWidget);
    expect(find.text('STD Mins'), findsOneWidget);
    expect(find.text('Mobile Mins'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Retail Orders hides Requests tab when empty and authenticated user is redirected off /auth/login',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _EmptyRequestsMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/auth/login');
    await tester.pumpAndSettle();
    expect(find.text('Sign In'), findsNothing);
    expect(find.text('Overview'), findsWidgets);

    await _signInAndSettle(tester, 'retail.demo');
    _routerOf(tester).go('/retail/orders');
    await tester.pumpAndSettle();
    expect(find.text('New Order'), findsOneWidget);
    expect(find.textContaining('Requests ('), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Profile sheet renders dynamic customerCode instead of hardcoded CUS-000001',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _CustomCustomerCodeMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/public/home',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();

    expect(find.text('Customer · CUS-000099'), findsOneWidget);
    expect(find.textContaining('CUS-000001'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Splash cold launch restores persisted Customer session and lands on pending push deep link',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = MockNexusRepository(
      initialSession: const SessionState(
        csrfToken: 'persisted-csrf',
        username: 'customer.demo',
        displayName: 'Tran Minh B',
        role: 'Customer',
        customerId: 1,
        customerCode: 'CUS-000001',
      ),
    );

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/splash',
      ),
    );
    await tester.pump();
    final ctx = tester.element(find.byType(NexusSplashScreen));
    NexusScope.read(ctx).setPendingDeepLink('/customer/bills');

    // Full animated splash plays then routes straight to /customer/bills without hitting /auth/login.
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();

    expect(find.text('Monthly invoices & online payments'), findsOneWidget);
    expect(find.text('Sign In'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
