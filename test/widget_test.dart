import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:app_nexus_service/core/data/mock_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/customer/paypal_checkout_sheet.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';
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

class _StaffOutletProfileMockRepository extends MockNexusRepository {
  StaffProfileModel _profile = const StaffProfileModel(
    id: 2,
    username: 'retail.demo',
    displayName: 'Retail Outlet #101',
    role: 'Retail',
    active: true,
    retailShopId: 1,
    retailShopCode: 'RS-HN1',
    retailShopName: 'Hanoi Flagship',
    retailShopCityCode: '101',
  );

  @override
  Future<StaffProfileModel> getStaffProfile() async => _profile;

  @override
  Future<StaffProfileModel> updateStaffProfile({
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    _profile = StaffProfileModel(
      id: _profile.id,
      username: _profile.username,
      displayName: trimmed,
      role: _profile.role,
      active: _profile.active,
      retailShopId: _profile.retailShopId,
      retailShopCode: _profile.retailShopCode,
      retailShopName: _profile.retailShopName,
      retailShopCityCode: _profile.retailShopCityCode,
    );
    return _profile;
  }
}

class _HasFeedbackOrderMockRepository extends MockNexusRepository {
  static const _ratedOrder = OrderModel(
    code: 'B0000000088',
    requestId: 88,
    status: 'Connected',
    customerName: 'Tran Minh B',
    customerCode: 'CUS-000001',
    customerPhone: '+84912345678',
    cityCode: '101',
    address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
    planName: 'BB Basic',
    type: ServiceType.broadband,
    connectionCount: 1,
    snapshotPrice: 225.00,
    hasNexusLandline: false,
    createdAt: '2026-12-01 08:00 UTC',
    depositStatus: 'Collected',
    depositCollected: 500.00,
    depositRequired: 500.00,
    bulkDiscountPercent: 0,
    accountId: 'B101000000000088',
    hasFeedback: true,
    timeline: [],
  );

  @override
  Future<List<OrderModel>> listCustomerOrders() async => const [_ratedOrder];

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) async =>
      const OrderDetailModel(
        order: _ratedOrder,
        history: [],
        feedback: [],
      );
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

class _FreshPlanChangesMockRepository extends MockNexusRepository {
  final List<PlanChangeRequestModel> _customChanges = [];

  @override
  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges() async =>
      List.unmodifiable(_customChanges);

  @override
  Future<PlanChangeRequestModel> submitCustomerPlanChange({
    required int connectionId,
    required int targetPlanId,
    String? note,
  }) async {
    final created = PlanChangeRequestModel(
      id: 901,
      connectionId: connectionId,
      accountId: 'B101000000000001',
      customerName: 'Tran Minh B',
      currentPlanName: 'BB Basic',
      targetPlanName: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      requestedBy: 'customer.demo',
      requestedAt: '2026-12-21 08:00 UTC',
      status: 'Pending',
      note: note ?? '',
      targetPlanId: targetPlanId,
    );
    _customChanges.add(created);
    return created;
  }
}

/// Mirrors the live backend contract where installed ServiceOrders keep
/// `status == 'Connected'` while their linked Connections transition to
/// `TemporarilyInactive` (Suspended) or `PermanentlyInactive` (Terminated).
class _MixedConnectionLifecycleMockRepository extends MockNexusRepository {
  static const List<OrderModel> _orders = [
    OrderModel(
      code: 'B0000000001',
      requestId: 1,
      status: 'Connected',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Hanoi',
      planName: 'BB Basic',
      type: ServiceType.broadband,
      connectionCount: 1,
      snapshotPrice: 225.00,
      hasNexusLandline: false,
      createdAt: '2026-12-01 08:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      accountId: 'B101000000000001',
      timeline: [],
    ),
    OrderModel(
      code: 'D0000000002',
      requestId: 2,
      status: 'Connected',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Hanoi',
      planName: 'Dial-up 10h',
      type: ServiceType.dialUp,
      connectionCount: 1,
      snapshotPrice: 50.00,
      hasNexusLandline: true,
      createdAt: '2026-12-02 08:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 325.00,
      depositRequired: 325.00,
      bulkDiscountPercent: 0,
      accountId: 'D101000000000002',
      timeline: [],
    ),
    OrderModel(
      code: 'T0000000003',
      requestId: 3,
      status: 'Connected',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Hanoi',
      planName: 'Landline Monthly',
      type: ServiceType.landline,
      connectionCount: 1,
      snapshotPrice: 35.00,
      hasNexusLandline: false,
      createdAt: '2026-12-03 08:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 250.00,
      depositRequired: 250.00,
      bulkDiscountPercent: 0,
      accountId: 'T101000000000003',
      timeline: [],
    ),
    OrderModel(
      code: 'T0000000004',
      requestId: 4,
      status: 'Connected',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Hanoi',
      planName: 'Landline Office',
      type: ServiceType.landline,
      connectionCount: 1,
      snapshotPrice: 55.00,
      hasNexusLandline: false,
      createdAt: '2026-11-10 08:00 UTC',
      depositStatus: 'Refunded',
      depositCollected: 250.00,
      depositRequired: 250.00,
      bulkDiscountPercent: 0,
      accountId: 'T101000000000004',
      timeline: [],
    ),
  ];

  static const List<ConnectionModel> _connections = [
    ConnectionModel(
      id: 1,
      accountId: 'B101000000000001',
      orderCode: 'B0000000001',
      customerName: 'Tran Minh B',
      customerPhone: '+84912345678',
      cityCode: '101',
      planName: 'BB Basic',
      type: ServiceType.broadband,
      status: 'Active',
      activatedAt: '2026-12-01 10:00 UTC',
      equipmentName: 'Nexus Fiber ONT X2',
      connectionCount: 1,
      depositHeld: 500.00,
      refundStatus: 'Held',
    ),
    ConnectionModel(
      id: 2,
      accountId: 'D101000000000002',
      orderCode: 'D0000000002',
      customerName: 'Tran Minh B',
      customerPhone: '+84912345678',
      cityCode: '101',
      planName: 'Dial-up 10h',
      type: ServiceType.dialUp,
      status: 'Active',
      activatedAt: '2026-12-02 10:00 UTC',
      equipmentName: 'VDSL2 Dual-Band Modem',
      connectionCount: 1,
      depositHeld: 325.00,
      refundStatus: 'Held',
    ),
    ConnectionModel(
      id: 3,
      accountId: 'T101000000000003',
      orderCode: 'T0000000003',
      customerName: 'Tran Minh B',
      customerPhone: '+84912345678',
      cityCode: '101',
      planName: 'Landline Monthly',
      type: ServiceType.landline,
      status: 'TemporarilyInactive',
      activatedAt: '2026-12-03 10:00 UTC',
      equipmentName: 'Landline Desk Handset',
      connectionCount: 1,
      depositHeld: 250.00,
      refundStatus: 'Held',
      suspendReason: 'Overdue maintenance hold',
    ),
    ConnectionModel(
      id: 4,
      accountId: 'T101000000000004',
      orderCode: 'T0000000004',
      customerName: 'Tran Minh B',
      customerPhone: '+84912345678',
      cityCode: '101',
      planName: 'Landline Office',
      type: ServiceType.landline,
      status: 'PermanentlyInactive',
      activatedAt: '2026-11-10 10:00 UTC',
      equipmentName: 'Landline Desk Handset',
      connectionCount: 1,
      depositHeld: 0.00,
      refundStatus: 'Refunded',
    ),
  ];

  @override
  Future<List<OrderModel>> listCustomerOrders() async => _orders;

  @override
  Future<List<ConnectionModel>> listCustomerConnections() async => _connections;

  @override
  Future<List<BillingAccountModel>> listCustomerBilling() async => const [];

  @override
  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges() async =>
      const [];

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) async {
    final match = _orders.firstWhere(
      (o) => o.code == code,
      orElse: () => _orders.first,
    );
    return OrderDetailModel(order: match, history: const [], feedback: const []);
  }

  @override
  Future<OrderWorkflowModel> getCustomerOrderWorkflow(String code) async {
    final match = _orders.firstWhere(
      (o) => o.code == code,
      orElse: () => _orders.first,
    );
    return OrderWorkflowModel(
      order: match,
      depositRequired: match.depositRequired,
      depositCollected: match.depositCollected,
      depositRefunded: 0,
      depositStatus: match.depositStatus,
      additionalChargeSubtotal: 0,
      additionalChargeTax: 0,
      additionalChargeTotal: 0,
      additionalChargePaid: 0,
      additionalChargeRefunded: 0,
      additionalChargeRemaining: 0,
      stagePayments: const [],
      surveyReports: const [],
      installationReports: const [],
    );
  }
}

/// Brand-new customer with 0 active lines and 1 order still in provisioning.
class _PendingOnlyOrdersMockRepository extends MockNexusRepository {
  static const _pendingOrder = OrderModel(
    code: 'B0000000055',
    requestId: 55,
    status: 'SurveyPending',
    customerName: 'Tran Minh B',
    customerCode: 'CUS-000001',
    customerPhone: '+84912345678',
    cityCode: '101',
    address: '28 Nguyen Chi Thanh, Hanoi',
    planName: 'BB Basic',
    type: ServiceType.broadband,
    connectionCount: 1,
    snapshotPrice: 225.00,
    hasNexusLandline: false,
    createdAt: '2026-12-21 08:00 UTC',
    depositStatus: 'Collected',
    depositCollected: 500.00,
    depositRequired: 500.00,
    bulkDiscountPercent: 0,
    timeline: [],
  );

  @override
  Future<List<OrderModel>> listCustomerOrders() async => const [_pendingOrder];

  @override
  Future<List<ConnectionModel>> listCustomerConnections() async => const [];

  @override
  Future<List<BillingAccountModel>> listCustomerBilling() async => const [];
}

class _CustomerBillsLayoutMockRepository extends MockNexusRepository {
  _CustomerBillsLayoutMockRepository({this.allSettled = false});

  final bool allSettled;

  @override
  Future<List<BillingAccountModel>> listCustomerBilling() async => [
        // Deliberately placed first (like live API) to verify Closed accounts move to bottom
        const BillingAccountModel(
          accountId: 'T101000000000003',
          orderCode: 'T0000000003',
          customerName: 'Tran Minh B',
          customerCode: 'CUS-000001',
          planName: 'Landline Monthly',
          type: ServiceType.landline,
          cityCode: '101',
          connectionCount: 1,
          connectionStatus: 'PermanentlyInactive',
          invoiceStatus: 'NotBilled',
          currentTotal: 0.00,
          currentPaid: 0.00,
          currentDue: 35.00, // Backend cycle estimate must NOT display as owed
          depositHeld: 250.00,
          refundStatus: 'Pending',
          invoices: [],
          payments: [],
        ),
        const BillingAccountModel(
          accountId: 'D101000000000002',
          orderCode: 'D0000000002',
          customerName: 'Tran Minh B',
          customerCode: 'CUS-000001',
          planName: 'Dial-up 10h',
          type: ServiceType.dialUp,
          cityCode: '101',
          connectionCount: 1,
          connectionStatus: 'Active',
          invoiceStatus: 'Paid',
          currentTotal: 56.12,
          currentPaid: 56.12,
          currentDue: 0.00,
          depositHeld: 325.00,
          refundStatus: 'Held',
          invoices: [
            InvoiceModel(
              id: 201,
              invoiceNumber: 'INV-202612-0002',
              periodLabel: '2026-12-01 → 2026-12-31',
              rentalAmount: 50.00,
              callUsageAmount: 0.00,
              equipmentFee: 0.00,
              taxAmount: 6.12,
              previousDueBalance: 0.00,
              totalAmount: 56.12,
              paidAmount: 56.12,
              dueAmount: 0.00,
              status: 'Paid',
              billingPeriodEndIso: '2026-12-31T00:00:00Z',
              paidAt: '2026-12-10 09:00 UTC',
            ),
          ],
          payments: [
            PaymentRecordModel(
              receiptCode: 'RCP-0002',
              invoiceNumber: 'INV-202612-0002',
              amount: 56.12,
              paidAt: '2026-12-10 09:00 UTC',
              channel: 'CustomerPortal',
              actor: 'customer.demo',
              note: 'PayPal payment',
              method: 'PayPal',
            ),
            PaymentRecordModel(
              receiptCode: 'RCP-0001',
              invoiceNumber: 'INV-202611-0002',
              amount: 56.12,
              paidAt: '2026-11-10 09:00 UTC',
              channel: 'CustomerPortal',
              actor: 'customer.demo',
              note: 'PayPal payment',
              method: 'PayPal',
            ),
          ],
        ),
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
          invoiceStatus: allSettled ? 'Paid' : 'Unpaid',
          currentTotal: 252.54,
          currentPaid: allSettled ? 252.54 : 0.00,
          currentDue: allSettled ? 0.00 : 252.54,
          depositHeld: 500.00,
          refundStatus: 'Held',
          latestInvoiceId: 301,
          latestInvoiceNumber: 'INV-202612-0001',
          dueDate: allSettled ? null : '2027-01-07 00:00 UTC',
          invoices: [
            InvoiceModel(
              id: 301,
              invoiceNumber: 'INV-202612-0001',
              periodLabel: '2026-12-01 → 2026-12-31',
              rentalAmount: 225.00,
              callUsageAmount: 0.00,
              equipmentFee: 0.00,
              taxAmount: 27.54,
              previousDueBalance: 0.00,
              totalAmount: 252.54,
              paidAmount: allSettled ? 252.54 : 0.00,
              dueAmount: allSettled ? 0.00 : 252.54,
              status: allSettled ? 'Paid' : 'Unpaid',
              billingPeriodEndIso: '2026-12-31T00:00:00Z',
              dueDate: '2027-01-07 00:00 UTC',
            ),
          ],
          payments: const [],
        ),
      ];
}

class _CheckoutProbe extends MockNexusRepository {
  _CheckoutProbe(this.mode);
  final String mode;
  int creations = 0;
  final captures = <String>[];

  @override
  Future<PayPalOrderModel> createPayPalOrder(
    String accountId, {int? invoiceId, int? returnPort}
  ) async {
    creations++;
    if (mode == '503') {
      throw const NexusApiException(503, 'PayPal is unavailable.');
    }
    return super.createPayPalOrder(accountId, invoiceId: invoiceId);
  }

  @override
  Future<PayPalCaptureModel> capturePayPalOrder(
    String accountId, {required String payPalOrderId, int? invoiceId}
  ) async {
    captures.add(payPalOrderId);
    if (mode == 'timeout' && captures.length == 1) {
      throw const NexusApiException(0, 'Connection timed out.');
    }
    final result = await super.capturePayPalOrder(
      accountId, payPalOrderId: payPalOrderId, invoiceId: invoiceId,
    );
    if (mode == 'lost') {
      throw const NexusApiException(0, 'Response lost after settlement.');
    }
    return result;
  }
}

class _EvidenceOrderCustomerMockRepository extends MockNexusRepository {
  int fetchDocumentCalls = 0;

  static const _orderWithEvidence = OrderModel(
    code: 'B0000000077',
    requestId: 77,
    status: 'Connected',
    customerName: 'Tran Minh B',
    customerCode: 'CUS-000001',
    customerPhone: '+84912345678',
    cityCode: '101',
    address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
    planName: 'BB Basic',
    type: ServiceType.broadband,
    connectionCount: 1,
    snapshotPrice: 225.00,
    hasNexusLandline: false,
    createdAt: '2026-12-01 08:00 UTC',
    depositStatus: 'Collected',
    depositCollected: 500.00,
    depositRequired: 500.00,
    bulkDiscountPercent: 0,
    accountId: 'B101000000000077',
    hasFeedback: true,
    timeline: [],
  );

  @override
  Future<List<OrderModel>> listCustomerOrders() async =>
      const [_orderWithEvidence];

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) async =>
      const OrderDetailModel(
        order: _orderWithEvidence,
        history: [],
        feedback: [],
      );

  @override
  Future<OrderWorkflowModel> getCustomerOrderWorkflow(String code) async =>
      const OrderWorkflowModel(
        order: _orderWithEvidence,
        depositRequired: 500.00,
        depositCollected: 500.00,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 0,
        additionalChargeTax: 0,
        additionalChargeTotal: 0,
        additionalChargePaid: 0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        stagePayments: [],
        surveyReports: [
          SurveyReportModel(
            id: 771,
            version: 1,
            distanceMeters: 65.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 1,
            recommendedProductName: 'Nexus Fiber ONT X2',
            proposedEquipmentFee: 0,
            proposedInstallationFee: 0,
            siteNotes: 'Survey verified cleanly.',
            attachmentDocumentId: 101,
            attachmentFileName: 'survey_77.png',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-12-02 09:00 UTC',
            decision: 'Approved',
            approvedEquipmentFee: 0,
            approvedMaterialFee: 0,
            approvedInstallationFee: 0,
            approvedSubtotal: 0,
            taxRate: 0.1224,
            taxAmount: 0,
            approvedAdditionalTotal: 0,
            materials: [],
          ),
        ],
        installationReports: [
          InstallationReportModel(
            id: 772,
            version: 1,
            assignedProductId: 1,
            assignedProductName: 'Nexus Fiber ONT X2',
            serialNumber: 'ONT-77-001',
            equipmentQuantity: 1,
            portOrLineCode: 'OLT-HN1-P07',
            signalTestPassed: true,
            measuredSpeedKbps: 2048,
            signalNote: '',
            customerRepresentative: 'Tran Minh B',
            customerAccepted: true,
            handoverNote: 'Installed cleanly.',
            attachmentDocumentId: 102,
            attachmentFileName: 'handover_77.png',
            installedBy: 'technical.demo',
            installedAt: '2026-12-03 10:00 UTC',
            decision: 'Approved',
            materials: [],
          ),
        ],
      );

  @override
  Future<Uint8List> fetchDocumentBytes(int documentId) async {
    fetchDocumentCalls++;
    throw const NexusApiException(403, 'Customers cannot download staff docs');
  }
}

class _IndividualProfileMockRepository extends MockNexusRepository {
  CustomerProfileModel _profile = const CustomerProfileModel(
    id: 1,
    code: 'CUS-000001',
    name: 'Tran Minh B',
    phone: '+84912345678',
    address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
    cityCode: '101',
    taxId: '0123456789',
    email: 'tran.minh.b@example.com',
    contactPerson: 'Nguyen Support',
    customerType: 'Individual',
    status: 'ACTIVE',
    username: 'customer.demo',
    active: true,
  );

  String? lastSavedContactPerson;
  String? lastSavedTaxId;
  String? lastSavedCustomerType;

  @override
  Future<CustomerProfileModel> getCustomerProfile() async => _profile;

  @override
  Future<CustomerProfileModel> updateCustomerProfile({
    required String name,
    required String phone,
    required String address,
    required String cityCode,
    String? email,
    String? contactPerson,
    String? taxId,
    String? customerType,
  }) async {
    lastSavedContactPerson = contactPerson;
    lastSavedTaxId = taxId;
    lastSavedCustomerType = customerType;
    _profile = CustomerProfileModel(
      id: _profile.id,
      code: _profile.code,
      name: name,
      phone: phone,
      address: address,
      cityCode: cityCode,
      taxId: taxId,
      email: email,
      contactPerson: contactPerson,
      customerType: _profile.customerType,
      status: _profile.status,
      username: _profile.username,
      active: _profile.active,
    );
    return _profile;
  }
}

class _SuspendedCustomerMockRepository extends MockNexusRepository {
  static const _unratedOrder = OrderModel(
    code: 'B0000000001',
    requestId: 101,
    status: 'Connected',
    customerName: 'Tran Minh B',
    customerCode: 'CUS-000001',
    customerPhone: '+84912345678',
    cityCode: '101',
    address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
    planName: 'BB Basic',
    type: ServiceType.broadband,
    connectionCount: 10,
    snapshotPrice: 225.00,
    hasNexusLandline: false,
    createdAt: '2026-11-18 08:20 UTC',
    depositStatus: 'Collected',
    depositCollected: 3750.00,
    depositRequired: 3750.00,
    bulkDiscountPercent: 25,
    accountId: 'B101000000000001',
    activatedAt: '2026-11-20 14:05 UTC',
    assignedProductName: 'Nexus Fiber ONT X2',
    hasFeedback: false,
    timeline: [],
  );

  @override
  Future<CustomerProfileModel> getCustomerProfile() async {
    final base = await super.getCustomerProfile();
    return CustomerProfileModel(
      id: base.id,
      code: base.code,
      name: base.name,
      phone: base.phone,
      address: base.address,
      cityCode: base.cityCode,
      taxId: base.taxId,
      email: base.email,
      contactPerson: base.contactPerson,
      customerType: base.customerType,
      status: 'SUSPENDED',
      username: base.username,
      active: base.active,
    );
  }

  @override
  Future<List<OrderModel>> listCustomerOrders() async => const [_unratedOrder];

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) async =>
      const OrderDetailModel(
        order: _unratedOrder,
        history: [],
        feedback: [],
      );

  @override
  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges() async =>
      const [];
}

class _BillingEndDateCheckMockRepository extends MockNexusRepository {
  String? lastPeriodStart;
  String? lastPeriodEnd;

  @override
  Future<List<BillingAccountModel>> listBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) async {
    final base = await super.listBillingAccounts(
      query: query,
      status: status,
      cityCode: cityCode,
    );
    return base.map((acc) {
      if (acc.accountId != 'B101000000000001' || acc.invoices.isEmpty) {
        return acc;
      }
      final first = acc.invoices.first;
      return BillingAccountModel(
        accountId: acc.accountId,
        orderCode: acc.orderCode,
        customerName: acc.customerName,
        customerCode: acc.customerCode,
        planName: acc.planName,
        type: acc.type,
        cityCode: acc.cityCode,
        connectionCount: acc.connectionCount,
        connectionStatus: acc.connectionStatus,
        invoiceStatus: acc.invoiceStatus,
        currentTotal: acc.currentTotal,
        currentPaid: acc.currentPaid,
        currentDue: acc.currentDue,
        depositHeld: acc.depositHeld,
        refundStatus: acc.refundStatus,
        latestInvoiceId: acc.latestInvoiceId,
        latestInvoiceNumber: acc.latestInvoiceNumber,
        dueDate: acc.dueDate,
        paidAt: acc.paidAt,
        invoices: [
          InvoiceModel(
            id: first.id,
            invoiceNumber: first.invoiceNumber,
            periodLabel: '2026-12-01 → 2026-12-31',
            rentalAmount: first.rentalAmount,
            callUsageAmount: first.callUsageAmount,
            equipmentFee: first.equipmentFee,
            taxAmount: first.taxAmount,
            previousDueBalance: first.previousDueBalance,
            totalAmount: first.totalAmount,
            paidAmount: first.paidAmount,
            dueAmount: first.dueAmount,
            status: first.status,
            billingPeriodEndIso: '2026-12-31T00:00:00Z',
          ),
          ...acc.invoices.skip(1),
        ],
        payments: acc.payments,
      );
    }).toList();
  }

  @override
  Future<BillingAccountModel> createInvoice(
    String accountId, {
    double localMinutes = 0,
    double stdMinutes = 0,
    num? mobileMinutes,
    double equipmentFee = 0,
    String? periodStart,
    String? periodEnd,
  }) async {
    lastPeriodStart = periodStart;
    lastPeriodEnd = periodEnd;
    return super.createInvoice(
      accountId,
      localMinutes: localMinutes,
      stdMinutes: stdMinutes,
      mobileMinutes: mobileMinutes,
      equipmentFee: equipmentFee,
      periodStart: periodStart,
      periodEnd: periodEnd,
    );
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Animated splash plays and transitions directly to Sign In when signed out',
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

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign in to your Nexus account.'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.back), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(find.text('Plans'), findsNothing);
    expect(find.text('Track'), findsNothing);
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

  testWidgets(
      'Login wavy hero root screen (no AppBar/Back, empty inputs, Forgot Password sheet, 3x2 role tiles) and removed /public/* redirects work cleanly',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    await tester.pumpWidget(
      NexusApp(
        repository: MockNexusRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nexus'), findsOneWidget);
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign in to your Nexus account.'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byIcon(CupertinoIcons.back), findsNothing);

    // Username & Password start empty (no pre-filled demo credentials)
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.length, 2);
    expect(fields[0].controller?.text, isEmpty);
    expect(fields[1].controller?.text, isEmpty);

    // Forgot password? opens the Retail / Admin guidance sheet cleanly
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Password Reset'), findsOneWidget);
    expect(find.text('Temporary Subscriber Password'), findsOneWidget);
    expect(find.text('Custom Subscriber or Staff Password'), findsOneWidget);
    await tester.tap(find.text('Got It'));
    await tester.pumpAndSettle();

    expect(find.text('or quick demo'), findsOneWidget);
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
    expect(find.textContaining('Create an account'), findsNothing);
    expect(find.text('Register'), findsNothing);
    final retailNote = find.textContaining(
      'Accounts are issued at Nexus Retail outlets.',
    );
    await _scrollIntoView(tester, retailNote);
    expect(retailNote, findsOneWidget);

    // Removed /public/* routes redirect cleanly to /auth/login
    for (final removedRoute in const [
      '/public/home',
      '/public/plans',
      '/public/track',
    ]) {
      _routerOf(tester).go(removedRoute);
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.byIcon(CupertinoIcons.back), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'All 6 authenticated roles, 20 routes, tabs, and sheets render cleanly with zero overflows or pending timers',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final mockRepo = MockNexusRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: mockRepo,
        initialLocation: '/auth/login',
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

    // Customer Orders: shows orders directly (no pending-requests section); rated order shows rating
    final confirmedOrders = await mockRepo.listCustomerOrders();
    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();
    expect(find.text('Request'), findsNothing);
    expect(find.text('New Service Request'), findsNothing);
    expect(find.textContaining('PENDING REQUESTS'), findsNothing);
    expect(confirmedOrders.any((o) => o.code == 'B0000000001'), isTrue);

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

    // Customer Bills: Current Invoice, Billing History, and full-balance PayPal payment sheet
    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();
    expect(find.text('Bills'), findsAtLeastNWidgets(1));
    expect(find.text('Pay with PayPal'), findsNWidgets(2));

    await tester.tap(find.text('BB Basic (10 Lines)'));
    await tester.pumpAndSettle();
    expect(find.text('Current Invoice'), findsOneWidget);
    await _scrollIntoView(tester, find.text('View History'));
    await tester.tap(find.text('View History'));
    await tester.pumpAndSettle();
    expect(find.text('Billing History'), findsOneWidget);
    await _closeSheet(tester);

    await _scrollIntoView(tester, find.text('Pay with PayPal'));
    await tester.tap(find.text('Pay with PayPal').first);
    await tester.pumpAndSettle();
    expect(find.text('Record Payment'), findsNothing);
    expect(find.text('Pay with PayPal'), findsNWidgets(3));
    expect(find.text('Invoice #'), findsOneWidget);
    expect(find.text('Service Plan'), findsOneWidget);
    expect(find.text('Amount Due (Full Balance)'), findsOneWidget);
    expect(find.text('PayPal / Online Payment'), findsOneWidget);
    expect(find.text('Partial Amount'), findsNothing);
    await _closeSheet(tester);

    // Customer Profile sheet: Tap to edit + Change Password + Sign Out (no Switch Account / Replay)
    _routerOf(tester).go('/customer/overview');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Tap to edit'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
    expect(find.text('Switch Account'), findsNothing);
    expect(find.text('Replay Launch Animation'), findsNothing);

    await tester.tap(find.text('Tran Minh B').last);
    await tester.pumpAndSettle();
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    await _closeSheet(tester);

    // Customer Change Password sheet: opens cleanly and enforces inline validation
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Current Password'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(
      find.text('12–128 characters, different from your current password'),
      findsOneWidget,
    );
    final updatePasswordBtn =
        find.widgetWithText(ElevatedButton, 'Update Password');
    await _scrollIntoView(tester, updatePasswordBtn);
    await tester.tap(updatePasswordBtn);
    await tester.pumpAndSettle();
    expect(find.text('Enter your current password'), findsOneWidget);
    expect(find.text('Enter a new password'), findsOneWidget);
    expect(find.text('Confirm your new password'), findsOneWidget);

    final passwordFields = find.byType(TextFormField);
    await _scrollIntoView(tester, passwordFields.at(0));
    await tester.enterText(passwordFields.at(0), 'Nexus-Demo-2026!');
    await _scrollIntoView(tester, passwordFields.at(1));
    await tester.enterText(passwordFields.at(1), 'Nexus-Demo-2026!');
    await _scrollIntoView(tester, passwordFields.at(2));
    await tester.enterText(passwordFields.at(2), 'Different-Pass-2026!');
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, updatePasswordBtn);
    await tester.tap(updatePasswordBtn);
    await tester.pumpAndSettle();
    expect(
      find.text('New password must be different from your current password'),
      findsOneWidget,
    );
    expect(find.text('Passwords do not match'), findsOneWidget);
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

    // Retail Customers: no standalone '+ New' button (customers are created via New Order); Edit Customer opens & saves cleanly
    _routerOf(tester).go('/retail/customers');
    await tester.pumpAndSettle();
    expect(find.text('New'), findsNothing);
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

    final cableField = find.widgetWithText(TextField, 'e.g., 120');
    await _scrollIntoView(tester, cableField);
    await tester.enterText(cableField, '113');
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
    expect(find.text('Est. Total'), findsNothing);
    expect(find.text('incl. 12.24% tax'), findsNothing);
    expect(find.text('Review & Price'), findsNothing);
    await _scrollIntoView(tester, find.text('Review Survey'));
    await tester.tap(find.text('Review Survey').first);
    await tester.pumpAndSettle();
    expect(find.text('Review Survey'), findsWidgets);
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

    // Staff Profile sheet: Tap to edit + Display Name edit + Change Password + Sign Out
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Tap to edit'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);

    await tester.tap(find.text('Tap to edit'));
    await tester.pumpAndSettle();
    expect(find.text('Staff Profile'), findsOneWidget);
    expect(find.text('Display Name'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Role'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Your display name'),
      'Operations Lead Updated',
    );
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Operations Lead Updated'), findsWidgets);
    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Current Password'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(find.text('Update Password'), findsOneWidget);
    await _closeSheet(tester);

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Staff Profile loads assigned retail outlet, edits Display Name, and exposes Change Password',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _StaffOutletProfileMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'retail.demo');
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();

    expect(find.text('Tap to edit'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
    await tester.tap(find.text('Tap to edit'));
    await tester.pumpAndSettle();

    expect(find.text('Staff Profile'), findsOneWidget);
    expect(find.text('Assigned Retail Outlet'), findsOneWidget);
    expect(find.text('RS-HN1 · Hanoi Flagship (City 101)'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Your display name'),
      'Retail Lead HN1',
    );
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Retail Lead HN1'), findsOneWidget);
    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();
    expect(find.text('Retail · @retail.demo'), findsOneWidget);
    expect(find.text('Update Password'), findsOneWidget);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Customer Orders displays Feedback Submitted and hides rating CTA when order.hasFeedback is true',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _HasFeedbackOrderMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Inactive & Pending (0)'), findsOneWidget);
    expect(find.text('In Progress'), findsNothing);
    expect(find.text('B0000000088'), findsOneWidget);
    expect(find.text('Feedback Submitted'), findsOneWidget);
    expect(find.text('How was the installation?'), findsNothing);
    expect(find.text('Rate'), findsNothing);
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
        initialLocation: '/auth/login',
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
        initialLocation: '/auth/login',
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
        initialLocation: '/auth/login',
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

  testWidgets(
      'Customer Overview removes Track Order, shows My Connections, Deposit summary sheet, pending guard, and Plan Change submission',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // 1. Default mock data already has a pending plan change for BB Basic -> guard blocks duplicate request
    await tester.pumpWidget(
      NexusApp(
        repository: MockNexusRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    expect(find.text('Track Order'), findsNothing);
    expect(find.text('MY CONNECTIONS'), findsOneWidget);

    // Deposit Held opens the Security Deposits breakdown sheet
    await tester.tap(find.text('Deposit Held'));
    await tester.pumpAndSettle();
    expect(find.text('Security Deposits'), findsOneWidget);
    await _closeSheet(tester);

    // Tapping BB Basic in MY CONNECTIONS jumps to My Orders (Active tab) and opens
    // OrderDetailSheet with Connection & Plan Change pending review guard
    await _scrollIntoView(tester, find.text('BB Basic').first);
    await tester.tap(find.text('BB Basic').first);
    await tester.pumpAndSettle();
    expect(find.text('Order B0000000001'), findsOneWidget);
    expect(find.text('CONNECTION & PLAN'), findsOneWidget);
    expect(
      find.text('Plan change to BB Pro Quarterly is pending review.'),
      findsOneWidget,
    );
    expect(find.text('Request Plan Change'), findsNothing);
    await _closeSheet(tester);
    expect(find.text('My Orders'), findsOneWidget);

    // 2. Active connection without pending change allows submitting a new Plan Change
    // directly from OrderDetailSheet after jumping from MY CONNECTIONS
    await tester.pumpWidget(
      NexusApp(
        key: const ValueKey('fresh-plan-changes-app'),
        repository: _FreshPlanChangesMockRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    expect(find.text('PLAN CHANGES'), findsNothing);

    await _scrollIntoView(tester, find.text('BB Basic').first);
    await tester.tap(find.text('BB Basic').first);
    await tester.pumpAndSettle();
    expect(find.text('Order B0000000001'), findsOneWidget);
    expect(find.text('Request Plan Change'), findsOneWidget);

    await tester.tap(find.text('Request Plan Change'));
    await tester.pumpAndSettle();
    expect(find.text('Submit Plan Change'), findsOneWidget);

    await tester.tap(find.text('Submit Plan Change'));
    await tester.pumpAndSettle();

    _routerOf(tester).go('/customer/overview');
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('PLAN CHANGES'));
    expect(find.text('PLAN CHANGES'), findsOneWidget);
    expect(find.text('Plan change pending'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Overview hero shows static amber breakdown when settled with inactive lines, and My Orders + Detail Sheet sync Suspended/Terminated statuses',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _MixedConnectionLifecycleMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');

    // 1. Overview Hero: amber 2/4 Active pill, explicit suspended/terminated breakdown,
    // no 'View orders' copy, and tapping hero does NOT navigate away when settled.
    expect(find.text('2/4 Active'), findsOneWidget);
    final ratioPill = tester.widget<StatusPill>(
      find.widgetWithText(StatusPill, '2/4 Active'),
    );
    expect(ratioPill.textColor, NexusColors.warningText);
    expect(ratioPill.backgroundColor, NexusColors.warningBg);
    expect(
      find.text('1 line suspended, 1 line terminated · All bills settled'),
      findsOneWidget,
    );
    expect(find.textContaining('View orders'), findsNothing);

    await tester.tap(find.text('2 Active Lines'));
    await tester.pumpAndSettle();
    // Still on Overview, did not jump to My Orders
    expect(find.text('MY CONNECTIONS'), findsOneWidget);
    expect(find.text('My Orders'), findsNothing);

    // 1b. Tapping a Suspended row in MY CONNECTIONS jumps straight to My Orders ->
    // Inactive & Pending -> Suspended chip and auto-opens Order T0000000003 sheet.
    await _scrollIntoView(tester, find.text('Landline Monthly'));
    await tester.tap(find.text('Landline Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('Order T0000000003'), findsOneWidget);
    expect(find.text('CONNECTION & PLAN'), findsOneWidget);
    expect(
      find.text('Suspended · Tech-Lead can reactivate connection'),
      findsOneWidget,
    );
    expect(
      find.text('Plan changes are available only for active connections.'),
      findsOneWidget,
    );
    await _closeSheet(tester);
    expect(find.text('My Orders'), findsOneWidget);
    expect(find.text('T0000000003'), findsOneWidget);
    expect(find.text('T0000000004'), findsNothing);

    // Returning to Overview and tapping Terminated row jumps to Terminated chip + T0000000004 sheet.
    _routerOf(tester).go('/customer/overview');
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Landline Office'));
    await tester.tap(find.text('Landline Office'));
    await tester.pumpAndSettle();
    expect(find.text('Order T0000000004'), findsOneWidget);
    expect(find.text('Connection permanently closed'), findsOneWidget);
    await _closeSheet(tester);
    expect(find.text('T0000000004'), findsOneWidget);
    expect(find.text('T0000000003'), findsNothing);

    // 2. My Orders tabs & filter chips still switch cleanly manually
    await tester.tap(find.text('Active (2)'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(StatusPill, 'Connected'), findsNWidgets(2));
    expect(find.text('B0000000001'), findsOneWidget);
    expect(find.text('D0000000002'), findsOneWidget);
    expect(find.text('T0000000003'), findsNothing);
    expect(find.text('T0000000004'), findsNothing);
    expect(find.text('In Progress'), findsNothing);

    await tester.tap(find.text('Inactive & Pending (2)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('All').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All').first);
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    final suspendedPill = tester.widget<StatusPill>(
      find.widgetWithText(StatusPill, 'Suspended'),
    );
    expect(suspendedPill.textColor, NexusColors.warningText);
    final terminatedPill = tester.widget<StatusPill>(
      find.widgetWithText(StatusPill, 'Terminated'),
    );
    expect(terminatedPill.textColor, NexusColors.dangerText);
    expect(
      find.text('Suspended · Overdue maintenance hold'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('In Progress').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('In Progress').first);
    await tester.pumpAndSettle();
    expect(find.text('No orders in progress'), findsOneWidget);

    // 3. Smart default: customer with 0 active orders and 1 pending order auto-lands
    // on 'Inactive & Pending (1)' so their provisioning order is visible immediately.
    await tester.pumpWidget(
      NexusApp(
        key: const ValueKey('pending-only-orders-app'),
        repository: _PendingOnlyOrdersMockRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();

    expect(find.text('Active (0)'), findsOneWidget);
    expect(find.text('Inactive & Pending (1)'), findsOneWidget);
    expect(find.text('B0000000055'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Customer Bills shows compact Balance Summary hero, prioritizes unpaid bills, isolates Closed Accounts cleanly, and hides History (0)',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // 1. Mixed state: 1 Unpaid + 1 Active Paid (2 payments) + 1 Terminated NotBilled (0 payments)
    await tester.pumpWidget(
      NexusApp(
        repository: _CustomerBillsLayoutMockRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();

    // Top summary hero shows Total Balance Due + $252.54 + 1 unpaid bill + Due date
    final expectedDue = formatShortDate('2027-01-07 00:00 UTC');
    final expectedPaid = formatShortDate('2026-12-10 09:00 UTC');
    final expectedNextCycle = formatShortDate('2026-12-31T00:00:00Z');
    expect(find.text('Total Balance Due'), findsOneWidget);
    expect(find.text('\$252.54'), findsNWidgets(2)); // hero + BB Basic card
    expect(find.text('1 unpaid bill · Due $expectedDue'), findsOneWidget);
    expect(find.text('Due $expectedDue · PayPal full balance'), findsOneWidget);
    expect(find.text('Billing period: 2026-12-01 → 2026-12-31'), findsOneWidget);
    expect(find.text('Total \$56.12 · Paid $expectedPaid'), findsOneWidget);
    expect(find.text('Next billing cycle: $expectedNextCycle'), findsOneWidget);

    // Unpaid BB Basic is sorted above Active Paid Dial-up 10h
    final bbY = tester.getTopLeft(find.text('BB Basic')).dy;
    final dialY = tester.getTopLeft(find.text('Dial-up 10h')).dy;
    expect(bbY, lessThan(dialY));

    // Tapping Paid Dial-up 10h shows Paid On & Next Billing Cycle inside Current Invoice sheet
    await tester.tap(find.text('Dial-up 10h'));
    await tester.pumpAndSettle();
    expect(find.text('Paid On'), findsOneWidget);
    expect(find.text('Next Billing Cycle'), findsOneWidget);
    await _closeSheet(tester);

    // Only real actions: Pay with PayPal on unpaid bill, History (2) on Dial-up 10h,
    // zero dead disabled buttons and zero History (0)
    expect(find.text('Pay with PayPal'), findsOneWidget);
    expect(find.text('History (2)'), findsOneWidget);
    expect(find.text('History (0)'), findsNothing);
    expect(find.text('Paid in Full'), findsNothing);
    expect(find.widgetWithText(StatusPill, 'Not Billed'), findsNothing);
    expect(find.text('Not Billed'), findsOneWidget); // status filter chip
    expect(find.text('Est. Cycle Rental'), findsNothing);
    expect(find.text('\$35.00'), findsNothing);

    // Closed Accounts section renders Terminated line cleanly at bottom
    await _scrollIntoView(tester, find.text('CLOSED ACCOUNTS'));
    expect(find.text('CLOSED ACCOUNTS'), findsOneWidget);
    expect(find.text('Landline Monthly'), findsOneWidget);
    expect(find.text('Service terminated · No balance due'), findsOneWidget);
    expect(find.text('Deposit refund pending · \$250.00'), findsOneWidget);

    // Tapping Landline Monthly opens sheet with Service Terminated + copyable Account ID + Deposit row
    await tester.tap(find.text('Landline Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('Service Terminated'), findsOneWidget);
    expect(
      find.widgetWithText(CopyableCodeBadge, 'T-101-000000000003'),
      findsOneWidget,
    );
    expect(find.text('Security Deposit (Refund Pending)'), findsOneWidget);
    await _closeSheet(tester);

    // 2. All settled state shows green All Bills Settled summary banner
    await tester.pumpWidget(
      NexusApp(
        key: const ValueKey('settled-bills-app'),
        repository: _CustomerBillsLayoutMockRepository(allSettled: true),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();

    expect(find.text('All Bills Settled'), findsOneWidget);
    expect(find.text('2 active lines in good standing'), findsOneWidget);
    expect(find.text('Pay with PayPal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Customer PayPal checkout handles cancellation gracefully and captures approved order with receipt sheet',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = MockNexusRepository();

    addTearDown(() {
      debugPayPalCheckoutLauncherOverride = null;
    });

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();

    expect(find.text('Pay with PayPal'), findsNWidgets(2));
    await tester.tap(find.text('Pay with PayPal').first);
    await tester.pumpAndSettle();

    expect(find.text('Approve securely in PayPal Sandbox checkout'), findsOneWidget);
    final continueBtn = find.textContaining('Continue to PayPal');
    expect(continueBtn, findsOneWidget);

    // 1. User cancels in PayPal Sandbox browser -> stays on sheet, bill stays unpaid
    debugPayPalCheckoutLauncherOverride = (_, _) async =>
        PayPalCallbackStatus.cancelled;
    await _scrollIntoView(tester, continueBtn);
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('Continue to PayPal'), findsOneWidget);

    // 2. User approves in PayPal Sandbox browser -> captures payment & shows Receipt sheet
    String? launchedApproveUrl;
    debugPayPalCheckoutLauncherOverride = (_, order) async {
      launchedApproveUrl = order.approveUrl;
      return PayPalCallbackStatus.approved;
    };
    await tester.tap(find.textContaining('Continue to PayPal'));
    await tester.pumpAndSettle();

    expect(launchedApproveUrl, contains('sandbox.paypal.com/checkoutnow?token='));
    expect(find.text('Payment Completed'), findsOneWidget);
    expect(find.text('Paid via PayPal'), findsOneWidget);
    expect(find.text('buyer.sandbox@example.com'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Paid invoice is settled; only 1 unpaid PayPal bill remains in mock data
    expect(find.text('Pay with PayPal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final mode in ['503', 'timeout', 'lost']) {
    testWidgets('PayPal handles $mode without a second order or direct settlement',
        (tester) async {
      _setPhoneViewport(tester);
      final repo = _CheckoutProbe(mode);
      var opened = 0;
      debugPayPalCheckoutLauncherOverride = (_, order) async {
        opened++;
        return PayPalCallbackStatus.approved;
      };
      addTearDown(() => debugPayPalCheckoutLauncherOverride = null);
      await tester.pumpWidget(NexusApp(repository: repo, initialLocation: '/auth/login'));
      await tester.pumpAndSettle();
      await _signInAndSettle(tester, 'customer.demo');
      _routerOf(tester).go('/customer/bills');
      await tester.pumpAndSettle();
      final pay = find.text('Pay with PayPal');
      await tester.tap(pay.first);
      await tester.pumpAndSettle();
      final next = find.textContaining('Continue to PayPal');
      await _scrollIntoView(tester, next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      if (mode == '503') {
        expect(next, findsOneWidget);
        expect(repo.captures, isEmpty);
        await _closeSheet(tester);
      } else if (mode == 'timeout') {
        final retry = find.text('Retry Confirmation');
        expect(retry, findsOneWidget);
        await _closeSheet(tester);
        await tester.tap(pay.first);
        await tester.pumpAndSettle();
        expect(retry, findsOneWidget);
        await _scrollIntoView(tester, retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(repo.captures, hasLength(2));
        expect(repo.captures.toSet(), hasLength(1));
        expect(find.text('Payment Completed'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
      } else {
        expect(repo.captures, hasLength(1));
        expect(next, findsNothing);
      }
      expect(repo.creations, 1);
      expect(opened, mode == '503' ? 0 : 1);
      final unpaid = (await repo.listCustomerBilling()).where((b) => b.isPayable);
      expect(unpaid, hasLength(mode == '503' ? 2 : 1));
      expect(pay, findsNWidgets(unpaid.length));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'Web parity (a): Technical Site Survey removes legacy fee inputs, auto-calculates cable > 100m, and requires attachment',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = MockNexusRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'technical.demo');
    _routerOf(tester).go('/technical/survey');
    await tester.pumpAndSettle();

    await _scrollIntoView(tester, find.text('Submit Survey'));
    await tester.tap(find.text('Submit Survey').first);
    await tester.pumpAndSettle();

    expect(find.text('Site Survey'), findsOneWidget);
    expect(find.text('Equipment Fee (\$)'), findsNothing);
    expect(find.text('Installation Fee (\$)'), findsNothing);
    expect(find.text('Add Material'), findsNothing);

    final distanceField = find.widgetWithText(TextField, 'e.g., 120');
    await _scrollIntoView(tester, distanceField);
    await tester.enterText(distanceField, '100');
    await tester.pumpAndSettle();
    expect(find.text('Within 100 m free allowance · \$0.00'), findsOneWidget);

    await tester.enterText(distanceField, '113');
    await tester.pumpAndSettle();
    expect(
      find.text('113 m − 100 m free = 13 m × \$0.10/m = \$1.30'),
      findsOneWidget,
    );
    expect(find.text('13 m · \$1.30'), findsOneWidget);
    expect(find.text('\$0.16'), findsOneWidget);
    expect(find.text('\$1.46'), findsOneWidget);

    // Submitting without a site photo attachment is blocked.
    final submitBtn = find.widgetWithText(ElevatedButton, 'Submit Survey').last;
    await _scrollIntoView(tester, submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();
    expect(
      find.text('Please attach a site survey photo before submitting.'),
      findsOneWidget,
    );
    expect(find.text('Site Survey'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Site Survey'), findsOneWidget);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Web parity (b): Technical Lifecycle hides all USD pricing and Tech-Lead Reactivate opens confirmation sheet',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = MockNexusRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    // Technical role: zero '$' text on list, detail sheet, and linked order reports.
    await _signInAndSettle(tester, 'technical.demo');
    _routerOf(tester).go('/technical/lifecycle');
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$'), findsNothing);

    await tester.tap(find.text('Tran Minh B').first);
    await tester.pumpAndSettle();
    expect(find.text('View Order Reports'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);

    await _scrollIntoView(tester, find.text('View Order Reports'));
    await tester.tap(find.text('View Order Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Order B0000000001'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    await _closeSheet(tester);

    // Tech-Lead role: zero '$' text + Reactivate opens confirmation sheet.
    await _signInAndSettle(tester, 'techlead.demo');
    _routerOf(tester).go('/techlead/lifecycle');
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$'), findsNothing);

    final reactivateBtn = find.widgetWithText(ElevatedButton, 'Reactivate');
    await _scrollIntoView(tester, reactivateBtn);
    await tester.tap(reactivateBtn.first);
    await tester.pumpAndSettle();
    expect(find.text('Reactivate Connection'), findsOneWidget);
    expect(find.text('Confirm Reactivation'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);

    await _scrollIntoView(tester, find.text('Confirm Reactivation'));
    await tester.tap(find.text('Confirm Reactivation'));
    await tester.pumpAndSettle();
    expect(find.text('Reactivate Connection'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Web parity (c): Customer OrderDetailSheet suppresses AuthenticatedEvidenceImage and makes zero document fetches',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _EvidenceOrderCustomerMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();

    expect(find.text('B0000000077'), findsOneWidget);
    await tester.tap(find.text('BB Basic').first);
    await tester.pumpAndSettle();

    expect(find.text('Order B0000000077'), findsOneWidget);
    expect(find.text('SURVEY REPORT (v1)'), findsOneWidget);
    expect(find.text('INSTALLATION REPORT (v1)'), findsOneWidget);
    expect(find.byType(AuthenticatedEvidenceImage), findsNothing);
    expect(repo.fetchDocumentCalls, 0);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Web parity (d): Individual Contact Person & Tax ID persist on Customer & Retail edit, and Suspended Customer shows banner & disables writes',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);

    // 1. Customer Edit Profile on Individual preserves Contact Person & Tax ID.
    final indRepo = _IndividualProfileMockRepository();
    await tester.pumpWidget(
      NexusApp(
        key: const ValueKey('individual-profile-app'),
        repository: indRepo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tap to edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Individual'), findsOneWidget);
    expect(find.text('Contact Person'), findsOneWidget);
    expect(find.text('Tax ID'), findsOneWidget);

    final contactField =
        find.widgetWithText(TextField, 'Optional primary contact');
    await _scrollIntoView(tester, contactField);
    expect(
      tester.widget<TextField>(contactField).controller?.text,
      'Nguyen Support',
    );
    final taxField = find.widgetWithText(TextField, 'Optional tax ID');
    expect(
      tester.widget<TextField>(taxField).controller?.text,
      '0123456789',
    );
    await tester.enterText(contactField, 'Nguyen Rep Updated');
    await tester.pumpAndSettle();

    final saveBtn = find.widgetWithText(ElevatedButton, 'Save Changes');
    await _scrollIntoView(tester, saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(indRepo.lastSavedContactPerson, 'Nguyen Rep Updated');
    expect(indRepo.lastSavedTaxId, '0123456789');
    expect(indRepo.lastSavedCustomerType, 'Individual');

    // 2. Retail Edit Customer on Individual keeps Contact Person & Tax ID visible and saved.
    await _signInAndSettle(tester, 'retail.demo');
    _routerOf(tester).go('/retail/customers');
    await tester.pumpAndSettle();

    await _scrollIntoView(tester, find.text('Nguyen Lan Anh'));
    await tester.tap(find.text('Nguyen Lan Anh').first);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Edit Customer'));
    await tester.tap(find.text('Edit Customer'));
    await tester.pumpAndSettle();

    expect(find.text('Contact Person (Optional)'), findsOneWidget);
    expect(find.text('Tax ID (Optional)'), findsOneWidget);
    final retailContact =
        find.widgetWithText(TextFormField, 'Primary representative');
    await _scrollIntoView(tester, retailContact);
    await tester.enterText(retailContact, 'Lan Anh Rep');
    final retailTax =
        find.widgetWithText(TextFormField, 'Enterprise tax registration');
    await _scrollIntoView(tester, retailTax);
    await tester.enterText(retailTax, '0987654321');
    await tester.pumpAndSettle();

    await _scrollIntoView(tester, find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    final savedCustomer =
        (await indRepo.listCustomers(query: 'CUS-000003')).single;
    expect(savedCustomer.customerType, 'Individual');
    expect(savedCustomer.contactPerson, 'Lan Anh Rep');
    expect(savedCustomer.taxId, '0987654321');
    expect(tester.takeException(), isNull);

    // 3. Suspended Customer shows 'Account Suspended' banner & disables PayPal + write CTAs.
    await tester.pumpWidget(
      NexusApp(
        key: const ValueKey('suspended-customer-app'),
        repository: _SuspendedCustomerMockRepository(),
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'customer.demo');
    expect(find.text('Account Suspended'), findsOneWidget);

    _routerOf(tester).go('/customer/orders');
    await tester.pumpAndSettle();
    expect(find.text('Account Suspended'), findsOneWidget);
    expect(find.text('Ratings disabled while suspended'), findsOneWidget);
    final rateInkWell = tester.widget<InkWell>(
      find.ancestor(of: find.text('Rate'), matching: find.byType(InkWell)).first,
    );
    expect(rateInkWell.onTap, isNull);
    await tester.tap(find.text('BB Basic').first);
    await tester.pumpAndSettle();
    expect(find.text('Request Plan Change'), findsNothing);
    expect(find.text('Rate This Connection (1–5 Stars)'), findsNothing);
    await _closeSheet(tester);

    _routerOf(tester).go('/customer/bills');
    await tester.pumpAndSettle();
    expect(find.text('Account Suspended'), findsOneWidget);
    final payPalButton = tester.widget<NexusPrimaryButton>(
      find.widgetWithText(NexusPrimaryButton, 'Pay with PayPal').first,
    );
    expect(payPalButton.onPressed, isNull);
    await tester.tap(find.text('BB Basic (10 Lines)'));
    await tester.pumpAndSettle();
    expect(find.text('Current Invoice'), findsOneWidget);
    expect(find.textContaining('Pay \$'), findsNothing);
    await _closeSheet(tester);

    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Account Suspended'), findsNWidgets(2)); // Bills + Profile sheet
    expect(find.text('Tap to view (read-only)'), findsOneWidget);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Web parity (e): Billing Generate Bill optional End Date, Reverse Payment, Deposits Action Needed + editable Amount, and no Card on Stage 1/2',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = _BillingEndDateCheckMockRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    // 1. Billing Accounts: Generate Bill leaves End Date blank/optional even with Start pre-filled.
    await _signInAndSettle(tester, 'billing.demo');
    _routerOf(tester).go('/billing/accounts');
    await tester.pumpAndSettle();

    await _scrollIntoView(tester, find.text('Generate Bill'));
    await tester.tap(find.text('Generate Bill').first);
    await tester.pumpAndSettle();
    expect(find.text('Billing Period (Optional)'), findsOneWidget);
    expect(find.text('Start: 2026-12-31'), findsOneWidget);
    expect(find.byTooltip('Clear Start Date'), findsOneWidget);
    expect(find.text('End Date (Auto from plan cycle)'), findsOneWidget);
    expect(find.byTooltip('Clear End Date'), findsNothing);

    await _scrollIntoView(tester, find.text('Publish Invoice'));
    await tester.tap(find.text('Publish Invoice'));
    await tester.pumpAndSettle();
    expect(repo.lastPeriodStart, '2026-12-31T00:00:00Z');
    expect(repo.lastPeriodEnd, isNull);

    // 2. Billing History exposes Reverse on eligible payment (PAY-0000000002 on T103000000000004).
    await _scrollIntoView(tester, find.text('T-103-000000000004'));
    final t4Card = find.ancestor(
      of: find.text('T-103-000000000004'),
      matching: find.byType(BentoCard),
    );
    final viewInvoiceBtn = find.descendant(
      of: t4Card.first,
      matching: find.text('View Invoice'),
    );
    await _scrollIntoView(tester, viewInvoiceBtn);
    await tester.tap(viewInvoiceBtn);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('View History'));
    await tester.tap(find.text('View History'));
    await tester.pumpAndSettle();
    expect(find.text('Billing History'), findsOneWidget);
    expect(find.text('PAY-0000000002'), findsOneWidget);
    expect(find.text('Reverse'), findsOneWidget);

    await _scrollIntoView(tester, find.text('Reverse'));
    await tester.tap(find.text('Reverse'));
    await tester.pumpAndSettle();
    expect(find.text('Reverse Payment'), findsOneWidget);
    expect(find.text('Reversal Reason (Required)'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'Duplicate counter entry',
    );
    await _scrollIntoView(tester, find.text('Confirm Reversal'));
    await tester.tap(find.text('Confirm Reversal'));
    await tester.pumpAndSettle();
    expect(find.text('Reverse Payment'), findsNothing);

    // 3. Billing Deposits defaults to Action Needed, shows Transaction History + editable Amount (USD).
    _routerOf(tester).go('/billing/deposits');
    await tester.pumpAndSettle();
    expect(find.text('Action Needed'), findsWidgets);
    expect(find.text('T0000000004'), findsOneWidget);
    expect(find.text('B0000000001'), findsNothing); // filtered out by Action Needed default

    await tester.tap(find.text('Nguyen Lan Anh').first);
    await tester.pumpAndSettle();
    expect(find.text('Deposit T0000000004'), findsOneWidget);
    expect(find.text('DEPOSIT HISTORY (1)'), findsOneWidget);
    expect(find.text('Collection · DEP-RCP-0004'), findsOneWidget);
    await _closeSheet(tester);

    final refundBtn = find.text('Refund \$500.00');
    await _scrollIntoView(tester, refundBtn);
    await tester.tap(refundBtn);
    await tester.pumpAndSettle();
    expect(find.text('Amount (USD)'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Bank Transfer'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text('Card'), findsNothing);
    final amountField = find.byType(TextFormField).first;
    await tester.enterText(amountField, '200.00');
    await tester.pumpAndSettle();
    expect(find.text('Confirm Refund \$200.00'), findsOneWidget);
    await _scrollIntoView(tester, find.text('Confirm Refund \$200.00'));
    await tester.tap(find.text('Confirm Refund \$200.00'));
    await tester.pumpAndSettle();
    expect(find.text('Refund \$300.00'), findsOneWidget);

    // 4. Stage 1 & Stage 2 payment sheets exclude 'Card' across Retail & Billing.
    // Reject pending Stage 2 on T0000000009 so both Retail Submit Extra Fee and
    // Billing Collect & Confirm Extra Fee sheets are active.
    await repo.rejectFinalPayment('T0000000009', reason: 'Re-collect check');

    _routerOf(tester).go('/billing/confirmations');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extra Fees').first);
    await tester.pumpAndSettle();
    final collectAndConfirm = find.text('Collect & Confirm (\$112.24)');
    await _scrollIntoView(tester, collectAndConfirm);
    await tester.tap(collectAndConfirm);
    await tester.pumpAndSettle();
    expect(find.text('Collect & Confirm Extra Fee'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Bank Transfer'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text('Card'), findsNothing);
    await _closeSheet(tester);

    await _signInAndSettle(tester, 'retail.demo');
    _routerOf(tester).go('/retail/orders');
    await tester.pumpAndSettle();

    final submitDepositBtn = find.text('Submit Deposit').first;
    await _scrollIntoView(tester, submitDepositBtn);
    await tester.tap(submitDepositBtn);
    await tester.pumpAndSettle();
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Bank Transfer'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text('Card'), findsNothing);
    await _closeSheet(tester);

    final extraFeeBtn = find.text('Extra Fee · \$112.24');
    await _scrollIntoView(tester, extraFeeBtn);
    await tester.tap(extraFeeBtn);
    await tester.pumpAndSettle();
    expect(find.text('Submit Extra Fee'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Bank Transfer'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text('Card'), findsNothing);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Web parity (f): Admin Plan Changes Approve/Reject sheet and Admin Customers Suspend/Reactivate flow work cleanly',
      (WidgetTester tester) async {
    _setPhoneViewport(tester);
    final repo = MockNexusRepository();

    await tester.pumpWidget(
      NexusApp(
        repository: repo,
        initialLocation: '/auth/login',
      ),
    );
    await tester.pumpAndSettle();

    await _signInAndSettle(tester, 'admin.demo');

    // 1. Admin Plan Changes Approve & Reject sheet.
    _routerOf(tester).go('/admin/catalog?tab=plan-changes');
    await tester.pumpAndSettle();

    expect(find.text('#301'), findsOneWidget);
    await tester.tap(find.text('#301'));
    await tester.pumpAndSettle();
    expect(find.text('Plan Change #301'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'Approved fiber tier upgrade',
    );
    await _scrollIntoView(tester, find.text('Approve'));
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Plan Change #301'), findsNothing);
    expect(find.widgetWithText(StatusPill, 'Approved'), findsOneWidget);

    await _scrollIntoView(tester, find.text('#302'));
    await tester.tap(find.text('#302'));
    await tester.pumpAndSettle();
    expect(find.text('Plan Change #302'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'Line currently suspended',
    );
    await _scrollIntoView(tester, find.text('Reject'));
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Plan Change #302'), findsNothing);
    expect(find.widgetWithText(StatusPill, 'Rejected'), findsOneWidget);

    // 2. Admin Directory Customers Suspend (2-step confirm) & Reactivate flow.
    _routerOf(tester).go('/admin/directory');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tran Minh B').first);
    await tester.pumpAndSettle();
    await _scrollIntoView(tester, find.text('Suspend Customer'));
    await tester.tap(find.text('Suspend Customer'));
    await tester.pumpAndSettle();
    expect(find.text('Suspend Customer Account?'), findsOneWidget);
    await _scrollIntoView(tester, find.text('Confirm Suspend'));
    await tester.tap(find.text('Confirm Suspend'));
    await tester.pumpAndSettle();

    expect(find.text('Reactivate Customer'), findsOneWidget);
    await _scrollIntoView(tester, find.text('Reactivate Customer'));
    await tester.tap(find.text('Reactivate Customer'));
    await tester.pumpAndSettle();

    expect(find.text('Suspend Customer'), findsOneWidget);
    await _closeSheet(tester);
    expect(tester.takeException(), isNull);
  });
}
