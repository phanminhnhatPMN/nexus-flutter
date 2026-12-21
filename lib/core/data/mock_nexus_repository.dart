import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';

/// Valid 1x1 PNG bytes for offline evidence preview in widget tests.
final Uint8List kMockPngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// In-memory mock implementation of [NexusRepository] for offline UI & widget tests.
class MockNexusRepository implements NexusRepository {
  MockNexusRepository({SessionState? initialSession})
      : _session = initialSession ?? SessionState.anonymous {
    _seed();
  }

  SessionState _session;
  final List<CityModel> _cities = List.of(NexusMockData.cities);
  final List<ServicePlanModel> _plans = List.of(NexusMockData.plans);
  final List<CustomerModel> _customers = List.of(NexusMockData.customers);
  final List<ServiceRequestModel> _requests =
      List.of(NexusMockData.pendingRequests);
  final List<OrderModel> _orders = [];
  final List<ConnectionModel> _connections = [];
  final List<EquipmentModel> _equipment = List.of(NexusMockData.equipment);
  final List<BillingAccountModel> _billing =
      List.of(NexusMockData.billingAccounts);
  final List<DepositLedgerModel> _deposits = List.of(NexusMockData.deposits);
  final List<PlanChangeRequestModel> _planChanges =
      List.of(NexusMockData.planChanges);
  final List<ConnectionLifecycleRequestModel> _lifecycleRequests = [];
  final List<StaffAccountModel> _employees = List.of(NexusMockData.staffAccounts);
  final List<OrderWorkflowModel> _workflowOrders = [];
  final Map<int, Uint8List> _documents = {};
  final Map<String, List<OrderFeedbackItem>> _feedbackByOrder = {};
  final List<RoleNotificationModel> _notifications = [];
  final Map<String, int?> _notificationCustomerIds = {};
  final Map<String, Set<String>> _readNotificationIdsByActor = {};
  final Map<String, ({String actorKey, String platform})> _pushTokens = {};
  final Map<String, String> _portalPasswords = {};
  final Map<String, String> _staffPasswords = {};
  final Random _credentialRandom = Random.secure();
  int _nextDocId = 103;
  int _nextId = 900;

  static const Map<int, ({String code, String name, String cityCode})>
      _mockRetailShops = {
    1: (code: 'HN-01', name: 'Hanoi Ba Dinh Shop', cityCode: '101'),
    2: (code: 'DN-02', name: 'Da Nang Center', cityCode: '103'),
  };

  static const Map<String, String> _canonicalCustomerTypes = {
    'individual': 'Individual',
    'corporate': 'Corporate',
    'enterprise': 'Enterprise',
    'government': 'Government',
  };

  CustomerProfileModel _customerProfile = const CustomerProfileModel(
    id: 1,
    code: 'CUS-000001',
    name: 'Tran Minh B',
    phone: '+84912345678',
    address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
    cityCode: '101',
    taxId: '0109283746',
    email: 'tran.minh.b@example.com',
    contactPerson: 'Tran Minh B',
    customerType: 'Corporate',
    status: 'ACTIVE',
    username: 'customer.demo',
    active: true,
  );

  void _seed() {
    for (final customer in _customers) {
      final username = customer.portalUsername?.trim().toLowerCase();
      if (username != null && username.isNotEmpty) {
        _portalPasswords[username] = 'Nexus-Demo-2026!';
      }
    }
    for (final emp in _employees) {
      if (emp.role.toLowerCase() != 'customer') {
        _staffPasswords[emp.username.toLowerCase()] = 'Nexus-Demo-2026!';
      }
    }
    _documents[101] = kMockPngBytes;
    _documents[102] = kMockPngBytes;

    _connections.addAll([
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
        activatedAt: '2026-11-20 14:05 UTC',
        equipmentName: 'Nexus Fiber ONT X2',
        connectionCount: 10,
        depositHeld: 3750.00,
        refundStatus: 'Held',
        isOverdue: true,
        overdueAmount: 2525.40,
      ),
      NexusMockData.connections[1],
      NexusMockData.connections[2],
    ]);

    _lifecycleRequests.addAll(const [
      ConnectionLifecycleRequestModel(
        id: 701,
        connectionId: 1,
        accountId: 'B101000000000001',
        customerName: 'Tran Minh B',
        customerPhone: '+84912345678',
        serviceType: 'B',
        planName: 'BB Basic',
        currentConnectionStatus: 'Active',
        action: 'Suspend',
        reason: 'Overdue balance exceeding 15-day grace window.',
        status: 'Pending',
        requestedAt: '2026-12-03 10:15 UTC',
        requestedById: 3,
        requestedByName: 'Field Ops Engineer',
        requestedByRole: 'Technical',
      ),
      ConnectionLifecycleRequestModel(
        id: 702,
        connectionId: 2,
        accountId: 'D102000000000009',
        customerName: 'Tran Minh B',
        customerPhone: '+84912345678',
        serviceType: 'D',
        planName: 'Dial-Up 60 Hours',
        currentConnectionStatus: 'TemporarilyInactive',
        action: 'Suspend',
        reason: 'Customer requested seasonal hold.',
        status: 'Approved',
        requestedAt: '2026-11-28 08:00 UTC',
        requestedById: 2,
        requestedByName: 'Retail Outlet #101',
        requestedByRole: 'Retail',
        reviewedById: 5,
        reviewedByName: 'TechLead Demo',
        reviewedAt: '2026-11-28 09:30 UTC',
        reviewNote: 'Verified with account holder.',
      ),
    ]);

    _feedbackByOrder['B0000000001'] = [
      const OrderFeedbackItem(
        id: 1,
        rating: 5,
        comment: 'Fast provisioning and stable 10-line corporate throughput.',
        createdAt: '2026-11-21 09:00 UTC',
      ),
    ];

    // Seed all 8 workflow stages + Connected
    final pendingOrder = NexusMockData.orders[1]; // B0000000004 (Pending)
    const pendingInitOrder = OrderModel(
      code: 'B0000000006',
      requestId: 107,
      status: 'PendingInitialBilling',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
      planName: 'BB Basic',
      type: ServiceType.broadband,
      connectionCount: 2,
      snapshotPrice: 225.00,
      hasNexusLandline: false,
      createdAt: '2026-12-03 08:15 UTC',
      depositStatus: 'Uncollected',
      depositCollected: 0.0,
      depositRequired: 1000.00,
      bulkDiscountPercent: 0,
      requestedProductId: 1,
      requestedProductName: 'Nexus Fiber ONT X2',
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-12-03 08:15 UTC',
          actor: 'retail.demo',
          note: 'Retail confirmed request.',
        ),
        OrderTimelineEntry(
          status: 'PendingInitialBilling',
          at: '2026-12-03 08:25 UTC',
          actor: 'retail.demo',
          note: 'Submitted Stage 1 deposit receipt (\$1,000.00, Cash).',
        ),
      ],
    );

    const surveyPendingOrder = OrderModel(
      code: 'D0000000007',
      requestId: 108,
      status: 'SurveyPending',
      customerName: 'Nguyen Lan Anh',
      customerCode: 'CUS-000003',
      customerPhone: '+84905112233',
      cityCode: '103',
      address: '45 Bach Dang, Hai Chau, Da Nang',
      planName: 'Dial-Up 60 Hours',
      type: ServiceType.dialUp,
      connectionCount: 1,
      snapshotPrice: 130.00,
      hasNexusLandline: false,
      createdAt: '2026-12-02 11:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 325.00,
      depositRequired: 325.00,
      bulkDiscountPercent: 0,
      requestedProductId: 2,
      requestedProductName: 'VDSL2 Dual-Band Modem',
      timeline: [
        OrderTimelineEntry(
          status: 'SurveyPending',
          at: '2026-12-02 11:30 UTC',
          actor: 'billing.demo',
          note: 'Billing confirmed Stage 1 deposit. Dispatched for field survey.',
        ),
      ],
    );

    const surveySubmittedOrder = OrderModel(
      code: 'B0000000008',
      requestId: 109,
      status: 'SurveySubmitted',
      customerName: 'VietTech Solutions Ltd',
      customerCode: 'CUS-000002',
      customerPhone: '+842838221100',
      cityCode: '102',
      address: '120 Le Loi, District 1, Ho Chi Minh City',
      planName: 'BB Basic',
      type: ServiceType.broadband,
      connectionCount: 1,
      snapshotPrice: 225.00,
      hasNexusLandline: false,
      createdAt: '2026-12-01 14:20 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      requestedProductId: 1,
      requestedProductName: 'Nexus Fiber ONT X2',
      timeline: [
        OrderTimelineEntry(
          status: 'SurveySubmitted',
          at: '2026-12-02 07:45 UTC',
          actor: 'technical.demo',
          note: 'Technical submitted Survey Report v1.',
          distanceOk: true,
          serverAvailable: true,
        ),
      ],
    );

    const finalBillingSubmittedOrder = OrderModel(
      code: 'T0000000009',
      requestId: 110,
      status: 'PendingFinalBilling',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
      planName: 'Landline STD Monthly',
      type: ServiceType.landline,
      connectionCount: 2,
      snapshotPrice: 75.00,
      hasNexusLandline: false,
      createdAt: '2026-11-30 10:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      additionalChargeTotal: 112.24,
      additionalChargePaid: 0.0,
      hasPendingStage2Payment: true,
      requestedProductId: 4,
      requestedProductName: 'Landline Desk Handset',
      timeline: [
        OrderTimelineEntry(
          status: 'PendingFinalBilling',
          at: '2026-12-01 09:30 UTC',
          actor: 'techlead.demo',
          note: 'Tech Lead approved Survey v1 (\$112.24 incl. 12.24% tax).',
        ),
      ],
    );

    const finalBillingZeroOrder = OrderModel(
      code: 'B0000000010',
      requestId: 111,
      status: 'PendingFinalBilling',
      customerName: 'VietTech Solutions Ltd',
      customerCode: 'CUS-000002',
      customerPhone: '+842838221100',
      cityCode: '102',
      address: '120 Le Loi, District 1, Ho Chi Minh City',
      planName: 'BB Corporate Yearly',
      type: ServiceType.broadband,
      connectionCount: 1,
      snapshotPrice: 2400.00,
      hasNexusLandline: false,
      createdAt: '2026-12-01 15:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      additionalChargeTotal: 0.0,
      additionalChargePaid: 0.0,
      requestedProductId: 3,
      requestedProductName: 'Enterprise Rack Router',
      timeline: [
        OrderTimelineEntry(
          status: 'PendingFinalBilling',
          at: '2026-12-02 09:00 UTC',
          actor: 'techlead.demo',
          note: 'Tech Lead approved Survey v1 (\$0.00 additional charges).',
        ),
      ],
    );

    const readyInstallOrder = OrderModel(
      code: 'B0000000011',
      requestId: 112,
      status: 'ReadyForInstallation',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      customerPhone: '+84912345678',
      cityCode: '101',
      address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
      planName: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      connectionCount: 1,
      snapshotPrice: 620.00,
      hasNexusLandline: false,
      createdAt: '2026-11-29 09:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      additionalChargeTotal: 56.12,
      additionalChargePaid: 56.12,
      requestedProductId: 1,
      requestedProductName: 'Nexus Fiber ONT X2',
      timeline: [
        OrderTimelineEntry(
          status: 'ReadyForInstallation',
          at: '2026-12-01 11:00 UTC',
          actor: 'billing.demo',
          note: 'Billing confirmed Stage 2 payment (\$56.12). Dispatched for installation.',
        ),
      ],
    );

    const installSubmittedOrder = OrderModel(
      code: 'B0000000012',
      requestId: 113,
      status: 'InstallationSubmitted',
      customerName: 'Nguyen Lan Anh',
      customerCode: 'CUS-000003',
      customerPhone: '+84905112233',
      cityCode: '103',
      address: '45 Bach Dang, Hai Chau, Da Nang',
      planName: 'BB Basic',
      type: ServiceType.broadband,
      connectionCount: 1,
      snapshotPrice: 225.00,
      hasNexusLandline: false,
      createdAt: '2026-11-27 10:00 UTC',
      depositStatus: 'Collected',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      additionalChargeTotal: 84.18,
      additionalChargePaid: 84.18,
      requestedProductId: 1,
      requestedProductName: 'Nexus Fiber ONT X2',
      timeline: [
        OrderTimelineEntry(
          status: 'InstallationSubmitted',
          at: '2026-12-03 15:20 UTC',
          actor: 'technical.demo',
          note: 'Technical submitted Installation Report v1.',
        ),
      ],
    );

    final connectedOrder = NexusMockData.orders[0]; // B0000000001 (Connected)

    _orders.addAll([
      pendingOrder,
      pendingInitOrder,
      surveyPendingOrder,
      surveySubmittedOrder,
      finalBillingSubmittedOrder,
      finalBillingZeroOrder,
      readyInstallOrder,
      installSubmittedOrder,
      connectedOrder,
    ]);

    _workflowOrders.addAll([
      OrderWorkflowModel(
        order: pendingOrder,
        depositRequired: pendingOrder.depositRequired,
        depositCollected: 0,
        depositRefunded: 0,
        depositStatus: 'Uncollected',
        additionalChargeSubtotal: 0,
        additionalChargeTax: 0,
        additionalChargeTotal: 0,
        additionalChargePaid: 0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        stagePayments: const [],
        surveyReports: const [],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: pendingInitOrder,
        depositRequired: 1000.00,
        depositCollected: 0,
        depositRefunded: 0,
        depositStatus: 'Uncollected',
        additionalChargeSubtotal: 0,
        additionalChargeTax: 0,
        additionalChargeTotal: 0,
        additionalChargePaid: 0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        requestedProductId: 1,
        requestedProductName: 'Nexus Fiber ONT X2',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 1,
            stage: 'InitialDeposit',
            status: 'PendingBilling',
            operationId: 'DEP-20261203-0006',
            amount: 1000.00,
            method: 'Cash',
            reference: 'RCP-STG1-0006',
            note: 'Customer paid deposit at counter.',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-03 08:25 UTC',
            retailShopId: 1,
          ),
        ],
        surveyReports: const [],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: surveyPendingOrder,
        depositRequired: 325.00,
        depositCollected: 325.00,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 0,
        additionalChargeTax: 0,
        additionalChargeTotal: 0,
        additionalChargePaid: 0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        requestedProductId: 2,
        requestedProductName: 'VDSL2 Dual-Band Modem',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 2,
            stage: 'InitialDeposit',
            status: 'Confirmed',
            operationId: 'DEP-20261202-0007',
            amount: 325.00,
            method: 'Card',
            reference: 'RCP-STG1-0007',
            note: 'Deposit confirmed.',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-02 11:10 UTC',
            confirmedBy: 'billing.demo',
            confirmedAt: '2026-12-02 11:30 UTC',
          ),
        ],
        surveyReports: const [],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: surveySubmittedOrder,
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
        requestedProductId: 1,
        requestedProductName: 'Nexus Fiber ONT X2',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 3,
            stage: 'InitialDeposit',
            status: 'Confirmed',
            operationId: 'DEP-20261201-0008',
            amount: 500.00,
            method: 'BankTransfer',
            reference: 'RCP-STG1-0008',
            note: 'Initial deposit verified.',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-01 14:30 UTC',
            confirmedBy: 'billing.demo',
            confirmedAt: '2026-12-01 15:00 UTC',
          ),
        ],
        surveyReports: const [
          SurveyReportModel(
            id: 11,
            version: 1,
            distanceMeters: 78.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 1,
            recommendedProductName: 'Nexus Fiber ONT X2',
            proposedEquipmentFee: 120.00,
            proposedInstallationFee: 45.00,
            siteNotes: 'Conduit clear; 78m outdoor fiber drop and wall box required.',
            attachmentDocumentId: 101,
            attachmentFileName: 'site_survey.png',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-12-02 07:45 UTC',
            decision: 'Pending',
            approvedEquipmentFee: 0,
            approvedMaterialFee: 0,
            approvedInstallationFee: 0,
            approvedSubtotal: 0,
            taxRate: 0.1224,
            taxAmount: 0,
            approvedAdditionalTotal: 0,
            materials: [
              SurveyMaterialItemModel(
                id: 501,
                itemName: 'Outdoor Fiber Drop Cable',
                unit: 'm',
                quantity: 80,
                unitPrice: 1.25,
                approvedQuantity: 80,
                approvedUnitPrice: 1.25,
                note: 'UV-jacketed single mode',
              ),
              SurveyMaterialItemModel(
                id: 502,
                itemName: 'Optical Wall Rosette',
                unit: 'pcs',
                quantity: 1,
                unitPrice: 15.00,
                approvedQuantity: 1,
                approvedUnitPrice: 15.00,
              ),
            ],
          ),
        ],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: finalBillingSubmittedOrder,
        depositRequired: 500.00,
        depositCollected: 500.00,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 100.00,
        additionalChargeTax: 12.24,
        additionalChargeTotal: 112.24,
        additionalChargePaid: 0.0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 112.24,
        requestedProductId: 4,
        requestedProductName: 'Landline Desk Handset',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 4,
            stage: 'InitialDeposit',
            status: 'Confirmed',
            operationId: 'DEP-20261130-0009',
            amount: 500.00,
            method: 'Cash',
            reference: 'RCP-STG1-0009',
            note: '',
            submittedBy: 'retail.demo',
            submittedAt: '2026-11-30 10:15 UTC',
            confirmedBy: 'billing.demo',
            confirmedAt: '2026-11-30 10:40 UTC',
          ),
          OrderStagePaymentModel(
            id: 5,
            stage: 'InstallationAdjustment',
            status: 'PendingBilling',
            operationId: 'ADJ-20261202-0009',
            amount: 112.24,
            method: 'BankTransfer',
            reference: 'RCP-STG2-0009',
            note: 'Post-survey cable & handset charge paid.',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-02 10:00 UTC',
          ),
        ],
        surveyReports: const [
          SurveyReportModel(
            id: 12,
            version: 1,
            distanceMeters: 35.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 4,
            recommendedProductName: 'Landline Desk Handset',
            proposedEquipmentFee: 45.00,
            proposedInstallationFee: 30.00,
            siteNotes: 'Copper pair termination verified.',
            attachmentDocumentId: 101,
            attachmentFileName: 'survey_landline.png',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-12-01 08:00 UTC',
            decision: 'Approved',
            reviewedBy: 'techlead.demo',
            reviewedAt: '2026-12-01 09:30 UTC',
            reviewNote: 'Approved with copper patch cable.',
            approvedEquipmentFee: 45.00,
            approvedMaterialFee: 25.00,
            approvedInstallationFee: 30.00,
            approvedSubtotal: 100.00,
            taxRate: 0.1224,
            taxAmount: 12.24,
            approvedAdditionalTotal: 112.24,
            materials: [
              SurveyMaterialItemModel(
                id: 503,
                itemName: 'CAT3 Copper Drop',
                unit: 'm',
                quantity: 35,
                unitPrice: 0.71,
                approvedQuantity: 35,
                approvedUnitPrice: 0.71,
              ),
            ],
          ),
        ],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: finalBillingZeroOrder,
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
        requestedProductId: 3,
        requestedProductName: 'Enterprise Rack Router',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 6,
            stage: 'InitialDeposit',
            status: 'Confirmed',
            operationId: 'DEP-20261201-0010',
            amount: 500.00,
            method: 'BankTransfer',
            reference: 'RCP-STG1-0010',
            note: '',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-01 15:10 UTC',
            confirmedBy: 'billing.demo',
            confirmedAt: '2026-12-01 15:30 UTC',
          ),
        ],
        surveyReports: const [
          SurveyReportModel(
            id: 13,
            version: 1,
            distanceMeters: 15.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 3,
            recommendedProductName: 'Enterprise Rack Router',
            proposedEquipmentFee: 0,
            proposedInstallationFee: 0,
            siteNotes: 'Existing building rack patch available.',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-12-02 08:30 UTC',
            decision: 'Approved',
            reviewedBy: 'techlead.demo',
            reviewedAt: '2026-12-02 09:00 UTC',
            reviewNote: 'Zero extra charges.',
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
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: readyInstallOrder,
        depositRequired: 500.00,
        depositCollected: 500.00,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 50.00,
        additionalChargeTax: 6.12,
        additionalChargeTotal: 56.12,
        additionalChargePaid: 56.12,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        requestedProductId: 1,
        requestedProductName: 'Nexus Fiber ONT X2',
        stagePayments: const [
          OrderStagePaymentModel(
            id: 7,
            stage: 'InstallationAdjustment',
            status: 'Confirmed',
            operationId: 'ADJ-20261201-0011',
            amount: 56.12,
            method: 'Cash',
            reference: 'RCP-STG2-0011',
            note: 'Settled.',
            submittedBy: 'retail.demo',
            submittedAt: '2026-12-01 10:30 UTC',
            confirmedBy: 'billing.demo',
            confirmedAt: '2026-12-01 11:00 UTC',
          ),
        ],
        surveyReports: const [
          SurveyReportModel(
            id: 14,
            version: 1,
            distanceMeters: 40.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 1,
            recommendedProductName: 'Nexus Fiber ONT X2',
            proposedEquipmentFee: 0,
            proposedInstallationFee: 50.00,
            siteNotes: 'Ready for fiber pull.',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-11-30 14:00 UTC',
            decision: 'Approved',
            reviewedBy: 'techlead.demo',
            reviewedAt: '2026-12-01 09:00 UTC',
            approvedEquipmentFee: 0,
            approvedMaterialFee: 0,
            approvedInstallationFee: 50.00,
            approvedSubtotal: 50.00,
            taxRate: 0.1224,
            taxAmount: 6.12,
            approvedAdditionalTotal: 56.12,
            materials: [],
          ),
        ],
        installationReports: const [],
      ),
      OrderWorkflowModel(
        order: installSubmittedOrder,
        depositRequired: 500.00,
        depositCollected: 500.00,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 75.00,
        additionalChargeTax: 9.18,
        additionalChargeTotal: 84.18,
        additionalChargePaid: 84.18,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        requestedProductId: 1,
        requestedProductName: 'Nexus Fiber ONT X2',
        stagePayments: const [],
        surveyReports: const [
          SurveyReportModel(
            id: 15,
            version: 1,
            distanceMeters: 42.0,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: 1,
            recommendedProductName: 'Nexus Fiber ONT X2',
            proposedEquipmentFee: 50.00,
            proposedInstallationFee: 25.00,
            siteNotes: 'Standard fiber drop.',
            attachmentDocumentId: 101,
            attachmentFileName: 'survey_12.png',
            surveyedBy: 'technical.demo',
            surveyedAt: '2026-11-28 09:00 UTC',
            decision: 'Approved',
            reviewedBy: 'techlead.demo',
            reviewedAt: '2026-11-28 11:00 UTC',
            approvedEquipmentFee: 50.00,
            approvedMaterialFee: 0,
            approvedInstallationFee: 25.00,
            approvedSubtotal: 75.00,
            taxRate: 0.1224,
            taxAmount: 9.18,
            approvedAdditionalTotal: 84.18,
            materials: [],
          ),
        ],
        installationReports: const [
          InstallationReportModel(
            id: 21,
            version: 1,
            assignedProductId: 1,
            assignedProductName: 'Nexus Fiber ONT X2',
            serialNumber: 'ONT-X2-2026-012',
            equipmentQuantity: 1,
            portOrLineCode: 'OLT-DN03-P14',
            signalTestPassed: true,
            measuredSpeedKbps: 2048,
            signalNote: 'Optical Rx -18.4 dBm · Zero packet loss',
            customerRepresentative: 'Nguyen Lan Anh',
            customerAccepted: true,
            handoverNote: 'Handed over ONT and optical patch cord.',
            attachmentDocumentId: 102,
            attachmentFileName: 'install_handover.png',
            installedBy: 'technical.demo',
            installedAt: '2026-12-03 15:20 UTC',
            decision: 'Pending',
            materials: [
              InstallationMaterialItemModel(
                id: 601,
                itemName: 'SC/APC Patch Cord',
                unit: 'pcs',
                quantity: 2,
                note: '3m indoor patch',
              ),
            ],
          ),
        ],
      ),
      OrderWorkflowModel(
        order: connectedOrder,
        depositRequired: connectedOrder.depositRequired,
        depositCollected: connectedOrder.depositCollected,
        depositRefunded: 0,
        depositStatus: 'Collected',
        additionalChargeSubtotal: 0,
        additionalChargeTax: 0,
        additionalChargeTotal: 0,
        additionalChargePaid: 0,
        additionalChargeRefunded: 0,
        additionalChargeRemaining: 0,
        stagePayments: const [],
        surveyReports: const [],
        installationReports: const [],
      ),
    ]);

    _seedNotifications();
  }

  void _seedNotifications() {
    final now = DateTime.now().toUtc();
    String ago(Duration d) => now.subtract(d).toIso8601String();

    void add(RoleNotificationModel item, {int? customerId}) {
      _notifications.add(item);
      _notificationCustomerIds[item.id] = customerId;
    }

    add(
      RoleNotificationModel(
        id: '101',
        role: 'Customer',
        title: 'New Invoice Issued',
        body: 'Your latest monthly invoice is ready to review and pay.',
        createdAt: ago(const Duration(minutes: 12)),
        isRead: false,
        route: '/customer/billing',
        orderCode: 'B0000000001',
      ),
      customerId: 1,
    );
    add(
      RoleNotificationModel(
        id: '102',
        role: 'Customer',
        title: 'Service Order Confirmed',
        body: 'Order B0000000001 has been confirmed by our store team.',
        createdAt: ago(const Duration(hours: 6)),
        isRead: true,
        route: '/customer/orders',
        orderCode: 'B0000000001',
      ),
      customerId: 1,
    );
    add(
      RoleNotificationModel(
        id: '201',
        role: 'Retail',
        title: 'Extra Charge Approved',
        body: 'Post-survey charges for order B0000000004 are ready to collect.',
        createdAt: ago(const Duration(minutes: 8)),
        isRead: false,
        route: '/retail/orders',
        orderCode: 'B0000000004',
      ),
    );
    add(
      RoleNotificationModel(
        id: '301',
        role: 'Technical',
        title: 'New Site Survey Ready',
        body: 'Order B0000000002 deposit is confirmed and ready for survey.',
        createdAt: ago(const Duration(minutes: 15)),
        isRead: false,
        route: '/technical/assessments/B0000000002',
        orderCode: 'B0000000002',
      ),
    );
    add(
      RoleNotificationModel(
        id: '401',
        role: 'TechLead',
        title: 'Survey Ready for Review',
        body: 'Order B0000000003 site survey is awaiting pricing review.',
        createdAt: ago(const Duration(minutes: 10)),
        isRead: false,
        route: '/tech-lead/surveys',
        orderCode: 'B0000000003',
      ),
    );
    add(
      RoleNotificationModel(
        id: '501',
        role: 'Billing',
        title: 'New Deposit to Confirm',
        body: 'A security deposit receipt is waiting for verification.',
        createdAt: ago(const Duration(minutes: 5)),
        isRead: false,
        route: '/billing/confirmations',
        orderCode: 'B0000000001',
      ),
    );
    add(
      RoleNotificationModel(
        id: '601',
        role: 'Admin',
        title: 'New Plan Change Request',
        body: 'A customer plan upgrade request is queued for review.',
        createdAt: ago(const Duration(minutes: 25)),
        isRead: false,
        route: '/admin/plan-changes',
        orderCode: 'B0000000001',
      ),
    );
  }

  String _notificationActorKey() =>
      '${_session.nexusRole.shortLabel}:${(_session.username ?? '').trim().toLowerCase()}';

  List<RoleNotificationModel> _scopedMockNotifications() {
    if (!_session.isAuthenticated || _session.nexusRole == NexusRole.public) {
      return const [];
    }
    final role = _session.nexusRole;
    final actorReads =
        _readNotificationIdsByActor[_notificationActorKey()] ?? const <String>{};
    return _notifications
        .where((item) {
          if (!item.matchesRole(role)) return false;
          if (role == NexusRole.customer) {
            final targetCustomerId = _notificationCustomerIds[item.id];
            return targetCustomerId != null &&
                targetCustomerId == _session.customerId;
          }
          return true;
        })
        .map(
          (item) =>
              actorReads.contains(item.id) ? item.copyWith(isRead: true) : item,
        )
        .toList();
  }

  // --- Auth & Session ---

  @override
  Future<SessionState> fetchSession() async => _session;

  @override
  Future<SessionState> login(String username, String password) async {
    if (password.trim().isEmpty) {
      throw const NexusApiException(401, 'Invalid username or password.');
    }
    final normalized = username.trim().toLowerCase();
    final matchedCustomer = _customers
        .where((c) => c.portalUsername?.trim().toLowerCase() == normalized)
        .firstOrNull;
    if (matchedCustomer != null) {
      final expected = _portalPasswords[normalized] ?? 'Nexus-Demo-2026!';
      if (password != expected) {
        throw const NexusApiException(401, 'Invalid username or password.');
      }
      _session = SessionState(
        csrfToken: 'mock-csrf-token',
        username: matchedCustomer.portalUsername,
        displayName: matchedCustomer.name,
        role: 'Customer',
        customerId: matchedCustomer.id,
        customerCode: matchedCustomer.code,
      );
      return _session;
    }

    final matched =
        _employees.where((e) => e.username.toLowerCase() == normalized);
    if (matched.isNotEmpty) {
      final emp = matched.first;
      if (!emp.active) {
        throw const NexusApiException(401, 'Invalid username or password.');
      }
      final expected = _staffPasswords[normalized] ?? 'Nexus-Demo-2026!';
      if (password != expected) {
        throw const NexusApiException(401, 'Invalid username or password.');
      }
      _session = SessionState(
        csrfToken: 'mock-csrf-token',
        username: emp.username,
        displayName: emp.displayName,
        role: emp.role,
      );
      return _session;
    }

    if (normalized == _customerProfile.username.toLowerCase()) {
      final expected = _portalPasswords[normalized] ?? 'Nexus-Demo-2026!';
      if (password != expected) {
        throw const NexusApiException(401, 'Invalid username or password.');
      }
      _session = SessionState(
        csrfToken: 'mock-csrf-token',
        username: _customerProfile.username,
        displayName: _customerProfile.name,
        role: 'Customer',
        customerId: _customerProfile.id,
        customerCode: _customerProfile.code,
      );
      return _session;
    }

    throw const NexusApiException(401, 'Invalid username or password.');
  }

  @override
  Future<SessionState> logout() async {
    _session = SessionState.anonymous;
    return _session;
  }

  // --- Staff Self-Service Profile & Password ---

  StaffAccountModel _requireAuthenticatedStaff() {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    if (_session.nexusRole == NexusRole.public ||
        _session.nexusRole == NexusRole.customer) {
      throw const NexusApiException(403, 'Staff account required.');
    }
    final usernameKey = (_session.username ?? '').trim().toLowerCase();
    final emp = _employees
        .where((e) => e.username.toLowerCase() == usernameKey)
        .firstOrNull;
    if (emp == null || !emp.active) {
      throw const NexusApiException(403, 'Staff account is inactive.');
    }
    return emp;
  }

  StaffProfileModel _toStaffProfile(StaffAccountModel emp) {
    final shop = emp.retailShopId != null
        ? _mockRetailShops[emp.retailShopId!]
        : null;
    return StaffProfileModel(
      id: emp.id,
      username: emp.username,
      displayName: emp.displayName,
      role: emp.role,
      active: emp.active,
      retailShopId: emp.retailShopId,
      retailShopCode: shop?.code,
      retailShopName: shop?.name,
      retailShopCityCode: shop?.cityCode,
    );
  }

  @override
  Future<StaffProfileModel> getStaffProfile() async =>
      _toStaffProfile(_requireAuthenticatedStaff());

  @override
  Future<StaffProfileModel> updateStaffProfile({
    required String displayName,
  }) async {
    final emp = _requireAuthenticatedStaff();
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const NexusApiException(400, 'Display name is required.');
    }
    if (trimmed.length > 100) {
      throw const NexusApiException(
        400,
        'Display name must be 100 characters or fewer.',
      );
    }
    final idx = _employees.indexWhere((e) => e.id == emp.id);
    final updated = StaffAccountModel(
      id: emp.id,
      username: emp.username,
      displayName: trimmed,
      role: emp.role,
      shopName: emp.shopName,
      active: emp.active,
      retailShopId: emp.retailShopId,
      customerId: emp.customerId,
    );
    if (idx >= 0) {
      _employees[idx] = updated;
    }
    _session = SessionState(
      csrfToken: _session.csrfToken,
      username: _session.username,
      displayName: trimmed,
      role: _session.role,
      customerId: _session.customerId,
      customerCode: _session.customerCode,
    );
    return _toStaffProfile(updated);
  }

  @override
  Future<void> changeStaffPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final emp = _requireAuthenticatedStaff();
    if (currentPassword.isEmpty) {
      throw const NexusApiException(400, 'Current password is required.');
    }
    if (newPassword.trim().isEmpty ||
        newPassword.length < 12 ||
        newPassword.length > 128) {
      throw const NexusApiException(
        400,
        'New password must be between 12 and 128 characters and cannot be blank.',
      );
    }
    final usernameKey = emp.username.toLowerCase();
    final expected = _staffPasswords[usernameKey] ?? 'Nexus-Demo-2026!';
    if (currentPassword != expected) {
      throw const NexusApiException(400, 'Current password is incorrect.');
    }
    if (newPassword == currentPassword) {
      throw const NexusApiException(
        400,
        'New password must be different from your current password.',
      );
    }
    _staffPasswords[usernameKey] = newPassword;
    // Mirror server-side SecurityStamp rotation wiping all FCM tokens for this actor.
    final actorKey = _notificationActorKey();
    _pushTokens.removeWhere((_, entry) => entry.actorKey == actorKey);
  }

  // --- Public ---

  @override
  Future<List<ServicePlanModel>> listPublicPlans() async =>
      _plans.where((p) => p.active).toList();

  @override
  Future<List<CityModel>> listPublicCities() async => List.of(_cities);

  int _committedQuantityForProduct(int productId, {int? excludeRequestId}) {
    var committed = 0;
    for (final w in _workflowOrders) {
      if (w.status == 'Connected' ||
          w.status == 'Cancelled' ||
          w.status == 'NotFeasible') {
        continue;
      }
      if (excludeRequestId != null && w.order.requestId == excludeRequestId) {
        continue;
      }
      final approvedSurvey = w.surveyReports
          .where((r) => r.decision == 'Approved')
          .lastOrNull;
      final effectiveId = approvedSurvey != null
          ? approvedSurvey.recommendedProductId
          : w.requestedProductId;
      if (effectiveId == productId) {
        committed += w.connectionCount < 1 ? 1 : w.connectionCount;
      }
    }
    for (final r in _requests) {
      if (excludeRequestId != null && r.id == excludeRequestId) continue;
      if (r.requestedProductId == productId) {
        committed += r.connectionCount < 1 ? 1 : r.connectionCount;
      }
    }
    return committed;
  }

  @override
  Future<List<PublicEquipmentModel>> listPublicEquipment() async {
    final items = _equipment
        .where((e) => e.active)
        .map(
          (e) => PublicEquipmentModel(
            id: e.id,
            name: e.name,
            description: e.description,
            replacementPrice: e.replacementPrice,
            inStock: (e.quantityInStock - _committedQuantityForProduct(e.id)) > 0,
          ),
        )
        .toList();
    items.sort((a, b) {
      if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  // --- Catalog ---

  @override
  Future<List<CityModel>> listCities() async => List.of(_cities);

  @override
  Future<List<ServicePlanModel>> listPlans() async => List.of(_plans);

  @override
  Future<List<EquipmentModel>> listEquipmentStock() async => List.of(_equipment);

  @override
  Future<List<EquipmentDemandModel>> listEquipmentDemand() async {
    int? effectiveProductIdFor(OrderWorkflowModel w) {
      final approvedSurvey = w.surveyReports
          .where((r) => r.decision == 'Approved')
          .lastOrNull;
      return approvedSurvey != null
          ? approvedSurvey.recommendedProductId
          : w.requestedProductId;
    }

    return _equipment.map((e) {
      final matchingOrders = _workflowOrders.where((w) =>
          w.status != 'Connected' &&
          w.status != 'Cancelled' &&
          w.status != 'NotFeasible' &&
          effectiveProductIdFor(w) == e.id);
      final committed =
          matchingOrders.fold<int>(0, (sum, w) => sum + w.connectionCount);
      final ordersCount = matchingOrders.length;
      final incoming = e.quantityInStock < 5 ? 10 : 0;
      final shortage = (committed - e.quantityInStock).clamp(0, 99999);
      return EquipmentDemandModel(
        productId: e.id,
        productName: e.name,
        quantityInStock: e.quantityInStock,
        committedOrdersCount: ordersCount,
        committedQuantity: committed,
        incomingPurchaseOrderQty: incoming,
        shortage: shortage,
        replacementPrice: e.replacementPrice,
      );
    }).toList();
  }

  // --- Customer Portal ---

  @override
  Future<CustomerProfileModel> getCustomerProfile() async {
    final activeId = _session.customerId;
    if (activeId != null && activeId != _customerProfile.id) {
      final matched = _customers.where((c) => c.id == activeId).firstOrNull;
      if (matched != null) {
        return CustomerProfileModel(
          id: matched.id,
          code: matched.code,
          name: matched.name,
          phone: matched.phone,
          address: matched.address,
          cityCode: matched.cityCode,
          taxId: matched.taxId,
          email: matched.email.isEmpty ? null : matched.email,
          contactPerson: matched.contactPerson,
          customerType: matched.customerType,
          status: matched.status,
          username: matched.portalUsername ?? _session.username ?? '',
          active: true,
        );
      }
    }
    return _customerProfile;
  }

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
    final prevName = _customerProfile.name;
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    final cleanAddress = address.trim();
    final cleanCityCode = cityCode.trim();
    String? normalizeOptional(String? value) {
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }

    // CustomerType is read-only on self-service profile updates; preserve existing classification.
    final rawExistingType = normalizeOptional(_customerProfile.customerType);
    final cleanType = rawExistingType == null
        ? 'Individual'
        : (_canonicalCustomerTypes[rawExistingType.toLowerCase()] ??
            rawExistingType);
    _ensureIndividualPhoneUnique(
      cleanPhone,
      cleanType,
      excludeCustomerId: _customerProfile.id,
    );
    final cleanEmail = normalizeOptional(email);
    final cleanContact = normalizeOptional(contactPerson);
    final cleanTaxId = normalizeOptional(taxId);

    _customerProfile = CustomerProfileModel(
      id: _customerProfile.id,
      code: _customerProfile.code,
      name: cleanName,
      phone: cleanPhone,
      address: cleanAddress,
      cityCode: cleanCityCode,
      taxId: cleanTaxId,
      email: cleanEmail,
      contactPerson: cleanContact,
      customerType: cleanType,
      status: _customerProfile.status,
      username: _customerProfile.username,
      active: _customerProfile.active,
    );

    if (_session.isAuthenticated && _session.customerId == _customerProfile.id) {
      _session = SessionState(
        csrfToken: _session.csrfToken,
        username: _session.username,
        displayName: cleanName,
        role: _session.role,
        customerId: _session.customerId,
        customerCode: _session.customerCode,
      );
    }

    _syncOwnedCustomerDetails(
      customerId: _customerProfile.id,
      customerCode: _customerProfile.code,
      previousName: prevName,
      newName: cleanName,
      newPhone: cleanPhone,
      newAddress: cleanAddress,
      newCityCode: cleanCityCode,
      email: cleanEmail ?? '',
      contactPerson: cleanContact,
      taxId: cleanTaxId,
      customerType: cleanType,
    );

    return _customerProfile;
  }

  @override
  Future<void> changeCustomerPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(
        401,
        'Authenticated customer session required.',
      );
    }
    if (_session.nexusRole != NexusRole.customer) {
      throw const NexusApiException(
        403,
        'Only Customer accounts can change their portal password here.',
      );
    }
    final usernameKey = (_session.username ?? '').trim().toLowerCase();
    final custIdx = _customers.indexWhere(
      (c) =>
          (_session.customerId != null && c.id == _session.customerId) ||
          (usernameKey.isNotEmpty &&
              c.portalUsername?.trim().toLowerCase() == usernameKey),
    );
    if (custIdx >= 0 && _customers[custIdx].status.toUpperCase() == 'SUSPENDED') {
      throw const NexusApiException(403, 'Customer account is suspended.');
    }
    if (newPassword.trim().isEmpty) {
      throw const NexusApiException(400, 'New password cannot be blank.');
    }
    if (newPassword.length < 12 || newPassword.length > 128) {
      throw const NexusApiException(
        400,
        'New password must be 12 to 128 characters.',
      );
    }
    final expectedPassword = _portalPasswords[usernameKey] ?? 'Nexus-Demo-2026!';
    if (currentPassword != expectedPassword) {
      throw const NexusApiException(400, 'Current password is incorrect.');
    }
    if (newPassword == currentPassword) {
      throw const NexusApiException(
        400,
        'New password must be different from your current password.',
      );
    }

    _portalPasswords[usernameKey] = newPassword;
    if (custIdx >= 0) {
      final prev = _customers[custIdx];
      _customers[custIdx] = CustomerModel(
        id: prev.id,
        code: prev.code,
        name: prev.name,
        phone: prev.phone,
        address: prev.address,
        cityCode: prev.cityCode,
        email: prev.email,
        customerType: prev.customerType,
        status: prev.status,
        taxId: prev.taxId,
        contactPerson: prev.contactPerson,
        portalUsername: prev.portalUsername,
        portalPasswordChangedByUser: true,
      );
    }
    // Mirror server-side SecurityStamp rotation wiping all FCM tokens for this actor.
    final actorKey = _notificationActorKey();
    _pushTokens.removeWhere((_, entry) => entry.actorKey == actorKey);
  }

  @override
  Future<List<OrderModel>> listCustomerOrders() async => _orders
      .where((o) => o.customerCode == _customerProfile.code)
      .toList();

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) =>
      getOrderDetail(code);

  @override
  Future<OrderWorkflowModel> getCustomerOrderWorkflow(String code) async =>
      _findWorkflow(code);

  @override
  Future<OrderFeedbackItem> submitCustomerOrderFeedback(
    String code, {
    required int rating,
    required String comment,
  }) async {
    if ((_feedbackByOrder[code] ?? const []).isNotEmpty) {
      throw const NexusApiException(
        409,
        'Feedback has already been submitted for this order.',
      );
    }
    final cleanComment = comment.trim();
    final item = OrderFeedbackItem(
      id: DateTime.now().millisecondsSinceEpoch,
      rating: rating,
      comment: cleanComment,
      createdAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
    );
    _feedbackByOrder[code] = [...(_feedbackByOrder[code] ?? const []), item];
    final orderIdx = _orders.indexWhere((o) => o.code == code);
    if (orderIdx >= 0) {
      _orders[orderIdx] = _copyOrder(
        _orders[orderIdx],
        hasFeedback: true,
        feedbackRating: rating,
        feedbackComment: cleanComment,
      );
    }
    final wfIdx = _workflowOrders.indexWhere((w) => w.code == code);
    if (wfIdx >= 0) {
      _workflowOrders[wfIdx] = _copyWorkflow(
        _workflowOrders[wfIdx],
        order: _copyOrder(
          _workflowOrders[wfIdx].order,
          hasFeedback: true,
          feedbackRating: rating,
          feedbackComment: cleanComment,
        ),
      );
    }
    return item;
  }

  @override
  Future<List<ConnectionModel>> listCustomerConnections() async => _connections
      .where((c) => c.customerName == _customerProfile.name)
      .toList();

  @override
  Future<List<BillingAccountModel>> listCustomerBilling() async => _billing
      .where((b) => b.customerCode == _customerProfile.code)
      .toList();

  // Offline billing fixture only. The live repository has no direct payment API.
  Future<BillingAccountModel> payCustomerInvoice(
    String accountId, {
    int? invoiceId,
    double? amount,
    String? note,
    String? reference,
    String? operationId,
  }) =>
      _applyPayment(
        accountId,
        amount: amount,
        invoiceId: invoiceId,
        channel: 'CustomerPortal',
        actor: _session.username ?? 'customer.demo',
        note: note ?? 'Online portal payment',
        method: 'PayPal',
        reference: (reference != null && reference.trim().isNotEmpty)
            ? reference.trim()
            : 'PP-${(operationId ?? generateOperationId('CUSTPAY')).substring(0, 8)}',
      );

  @override
  Future<PayPalOrderModel> createPayPalOrder(
    String accountId, {
    int? invoiceId,
    int? returnPort,
  }) async {
    final idx = _billing.indexWhere((b) => b.accountId == accountId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Billing account not found.');
    }
    final b = _billing[idx];
    if (b.latestInvoiceId == null || b.invoiceStatus == 'NotBilled') {
      throw const NexusApiException(
        409,
        'No active invoice is available for payment.',
      );
    }
    if (invoiceId != null && b.latestInvoiceId != invoiceId) {
      throw const NexusApiException(
        409,
        'Only the current active invoice can be paid.',
      );
    }
    if (b.invoiceStatus == 'Paid' || b.currentDue <= 0) {
      throw const NexusApiException(409, 'This invoice is already paid.');
    }
    final ppId = 'MOCKPP${++_nextId}ORDER';
    return PayPalOrderModel(
      payPalOrderId: ppId,
      approveUrl: 'https://www.sandbox.paypal.com/checkoutnow?token=$ppId',
      accountId: b.accountId,
      invoiceId: b.latestInvoiceId!,
      invoiceNumber: b.latestInvoiceNumber ?? 'INV-CURRENT',
      amount: b.currentDue,
      currency: 'USD',
    );
  }

  @override
  Future<PayPalCaptureModel> capturePayPalOrder(
    String accountId, {
    required String payPalOrderId,
    int? invoiceId,
  }) async {
    final cleanId = payPalOrderId.trim();
    if (!RegExp(r'^[A-Za-z0-9-]{9,57}$').hasMatch(cleanId)) {
      throw const NexusApiException(400, 'Invalid PayPal order ID format.');
    }
    final idx = _billing.indexWhere((b) => b.accountId == accountId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Billing account not found.');
    }
    final before = _billing[idx];
    final due = before.currentDue;
    final captureId = 'CAP-$cleanId';
    final updated = await _applyPayment(
      accountId,
      amount: due,
      invoiceId: invoiceId,
      channel: 'CustomerPortal',
      actor: _session.username ?? 'customer.demo',
      note: 'PayPal Sandbox (buyer.sandbox@example.com) · order $cleanId',
      method: 'PayPal',
      reference: captureId,
    );
    return PayPalCaptureModel(
      payPalOrderId: cleanId,
      captureId: captureId,
      payerEmail: 'buyer.sandbox@example.com',
      amountPaid: due,
      currency: 'USD',
      billing: updated,
    );
  }

  @override
  Future<List<DepositLedgerModel>> listCustomerDeposits() async => _deposits
      .where((d) => d.customerName == _customerProfile.name)
      .toList();

  @override
  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges() async =>
      _planChanges
          .where((p) => p.customerName == _customerProfile.name)
          .toList();

  @override
  Future<PlanChangeRequestModel> submitCustomerPlanChange({
    required int connectionId,
    required int targetPlanId,
    String? note,
  }) async {
    final conn = _connections.firstWhere(
      (c) => c.id == connectionId,
      orElse: () => _connections.first,
    );
    final plan = _plans.firstWhere(
      (p) => p.id == targetPlanId,
      orElse: () => _plans.first,
    );
    final req = PlanChangeRequestModel(
      id: 400 + _planChanges.length + 1,
      accountId: conn.accountId,
      customerName: conn.customerName,
      currentPlanName: conn.planName,
      targetPlanName: plan.name,
      type: conn.type,
      requestedBy: _session.username ?? 'customer.demo',
      requestedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      status: 'Pending',
      note: note?.trim() ?? '',
      connectionId: connectionId,
      targetPlanId: targetPlanId,
    );
    _planChanges.insert(0, req);
    return req;
  }

  // --- 8-Step TechLead Order Workflow ---

  @override
  Future<OrderWorkflowModel> getOrderWorkflow(String code) async =>
      _findWorkflow(code);

  @override
  Future<List<OrderWorkflowModel>> listBillingConfirmations({
    String? stage,
    String? query,
  }) async {
    final normalized = stage?.trim().toLowerCase();
    return _workflowOrders.where((w) {
      final matchesStage = switch (normalized) {
        'initial' || 'stage1' => w.status == 'PendingInitialBilling',
        'final' || 'stage2' => w.status == 'PendingFinalBilling',
        _ => w.status == 'PendingInitialBilling' ||
            w.status == 'PendingFinalBilling',
      };
      return matchesStage && _matchesQuery(w, query);
    }).toList();
  }

  @override
  Future<List<OrderWorkflowModel>> listTechnicalWorkflowQueue({
    String? stage,
    String? query,
  }) async {
    final normalized = stage?.trim().toLowerCase();
    return _workflowOrders.where((w) {
      final matchesStage = switch (normalized) {
        'survey' => w.status == 'SurveyPending',
        'installation' || 'install' => w.status == 'ReadyForInstallation',
        _ =>
          w.status == 'SurveyPending' || w.status == 'ReadyForInstallation',
      };
      return matchesStage && _matchesQuery(w, query);
    }).toList();
  }

  @override
  Future<List<OrderWorkflowModel>> listTechLeadWorkflowQueue({
    String? stage,
    String? query,
  }) async {
    final normalized = stage?.trim().toLowerCase();
    return _workflowOrders.where((w) {
      final matchesStage = switch (normalized) {
        'surveys' || 'survey' => w.status == 'SurveySubmitted',
        'activations' || 'installation' || 'install' =>
          w.status == 'InstallationSubmitted',
        _ => w.status == 'SurveySubmitted' ||
            w.status == 'InstallationSubmitted',
      };
      return matchesStage && _matchesQuery(w, query);
    }).toList();
  }

  @override
  Future<OrderWorkflowModel> submitInitialPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    String? note,
    String? operationId,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'Pending') {
      throw const NexusApiException(
        409,
        'Initial payment can only be submitted while the order is Pending.',
      );
    }
    if (w.pendingStage1Payment != null) {
      throw const NexusApiException(
        409,
        'A Stage 1 deposit submission is already pending Billing confirmation.',
      );
    }
    final remaining = (w.depositRequired - w.depositCollected).clamp(0.0, 999999.0);
    if ((amount - remaining).abs() > 0.005) {
      throw NexusApiException(
        400,
        'Stage 1 deposit submission must equal the required security deposit (\$${remaining.toStringAsFixed(2)}).',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final payment = OrderStagePaymentModel(
      id: ++_nextId,
      stage: 'InitialDeposit',
      status: 'PendingBilling',
      operationId: operationId ?? generateOperationId('DEP'),
      amount: amount,
      method: remaining == 0 ? 'Waiver' : method,
      reference: reference.trim(),
      note: note?.trim() ?? '',
      submittedBy: _session.username ?? 'retail.demo',
      submittedAt: nowLabel,
    );
    final updatedOrder = _copyOrder(w.order, status: 'PendingInitialBilling');
    final updated = _copyWorkflow(
      w,
      order: updatedOrder,
      stagePayments: [...w.stagePayments, payment],
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> confirmInitialPayment(
    String code, {
    String? note,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    final pending = w.pendingStage1Payment;
    if (w.status != 'PendingInitialBilling' || pending == null) {
      throw const NexusApiException(
        409,
        'No pending Stage 1 deposit submission found to confirm.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final nextCollected = roundUsd(w.depositCollected + pending.amount);
    final nextDepStatus = w.depositRequired == 0
        ? 'Waived'
        : nextCollected >= w.depositRequired
            ? 'Collected'
            : 'PartiallyCollected';
    final nextPayments = w.stagePayments
        .map((p) => p.id == pending.id
            ? OrderStagePaymentModel(
                id: p.id,
                stage: p.stage,
                status: 'Confirmed',
                operationId: p.operationId,
                amount: p.amount,
                method: p.method,
                reference: p.reference,
                note: p.note,
                submittedBy: p.submittedBy,
                submittedAt: p.submittedAt,
                retailShopId: p.retailShopId,
                confirmedBy: _session.username ?? 'billing.demo',
                confirmedAt: nowLabel,
              )
            : p)
        .toList();
    final updatedOrder = _copyOrder(
      w.order,
      status: 'SurveyPending',
      depositStatus: nextDepStatus,
      depositCollected: nextCollected,
    );
    final updated = _copyWorkflow(
      w,
      order: updatedOrder,
      depositCollected: nextCollected,
      depositStatus: nextDepStatus,
      stagePayments: nextPayments,
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> rejectInitialPayment(
    String code, {
    required String reason,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    final pending = w.pendingStage1Payment;
    if (w.status != 'PendingInitialBilling' || pending == null) {
      throw const NexusApiException(
        409,
        'No pending Stage 1 deposit submission found to reject.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final nextPayments = w.stagePayments
        .map((p) => p.id == pending.id
            ? OrderStagePaymentModel(
                id: p.id,
                stage: p.stage,
                status: 'Rejected',
                operationId: p.operationId,
                amount: p.amount,
                method: p.method,
                reference: p.reference,
                note: p.note,
                submittedBy: p.submittedBy,
                submittedAt: p.submittedAt,
                confirmedBy: _session.username ?? 'billing.demo',
                confirmedAt: nowLabel,
                rejectionReason: reason.trim(),
              )
            : p)
        .toList();
    final updatedOrder = _copyOrder(w.order, status: 'Pending');
    final updated = _copyWorkflow(
      w,
      order: updatedOrder,
      stagePayments: nextPayments,
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> submitSurveyReport(
    String code, {
    double? distanceMeters,
    required bool distanceOk,
    required bool serverAvailable,
    bool? landlineFeasible,
    int? recommendedProductId,
    double proposedEquipmentFee = 0,
    double proposedInstallationFee = 0,
    String? siteNotes,
    List<SurveyMaterialDraft> materials = const [],
    Uint8List? attachmentBytes,
    String? attachmentFileName,
    String? attachmentContentType,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'SurveyPending') {
      throw const NexusApiException(
        409,
        'Survey reports can only be submitted while the order is in SurveyPending.',
      );
    }
    final needsLandline =
        w.serviceType == ServiceType.dialUp && !w.order.hasNexusLandline;
    if (needsLandline && landlineFeasible == null) {
      throw const NexusApiException(
        400,
        'Check landline feasibility for this Dial-Up order.',
      );
    }
    int? docId;
    if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
      docId = _nextDocId++;
      _documents[docId] = attachmentBytes;
    }
    final int? prodId;
    if (w.requestedProductId != null) {
      if (recommendedProductId != null &&
          recommendedProductId != w.requestedProductId) {
        throw const NexusApiException(
          400,
          'Equipment is locked to the router selected when the service order was created.',
        );
      }
      prodId = w.requestedProductId;
    } else {
      prodId = recommendedProductId;
    }
    final prodName = prodId == null
        ? null
        : _equipment.where((e) => e.id == prodId).firstOrNull?.name;
    final nextVer = w.surveyReports.length + 1;
    final matItems = materials
        .map(
          (m) => SurveyMaterialItemModel(
            id: ++_nextId,
            itemName: m.itemName.trim(),
            unit: m.unit.trim().isEmpty ? 'unit' : m.unit.trim(),
            quantity: m.quantity,
            unitPrice: m.unitPrice,
            approvedQuantity: m.quantity,
            approvedUnitPrice: m.unitPrice,
            note: m.note?.trim(),
          ),
        )
        .toList();
    final report = SurveyReportModel(
      id: ++_nextId,
      version: nextVer,
      distanceMeters: distanceMeters,
      distanceOk: distanceOk,
      serverAvailable: serverAvailable,
      landlineFeasible: landlineFeasible,
      recommendedProductId: prodId,
      recommendedProductName: prodName,
      proposedEquipmentFee: proposedEquipmentFee,
      proposedInstallationFee: proposedInstallationFee,
      siteNotes: siteNotes?.trim() ?? '',
      attachmentDocumentId: docId,
      attachmentFileName: attachmentFileName,
      surveyedBy: _session.username ?? 'technical.demo',
      surveyedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      decision: 'Pending',
      approvedEquipmentFee: 0,
      approvedMaterialFee: 0,
      approvedInstallationFee: 0,
      approvedSubtotal: 0,
      taxRate: kNexusServiceTaxRate,
      taxAmount: 0,
      approvedAdditionalTotal: 0,
      materials: matItems,
    );
    final updatedOrder = _copyOrder(w.order, status: 'SurveySubmitted');
    final updated = _copyWorkflow(
      w,
      order: updatedOrder,
      surveyReports: [...w.surveyReports, report],
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> reviewSurveyReport(
    String code, {
    required String decision,
    double approvedEquipmentFee = 0,
    double approvedInstallationFee = 0,
    String? reviewNote,
    List<ReviewSurveyMaterialOverride> materials = const [],
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    final pending =
        w.surveyReports.where((r) => r.decision == 'Pending').lastOrNull;
    if (w.status != 'SurveySubmitted' || pending == null) {
      throw const NexusApiException(
        409,
        'No pending Survey Report found for Tech Lead review.',
      );
    }

    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    if (decision == 'RejectedForResurvey' || decision == 'NotFeasible') {
      final nextStatus =
          decision == 'RejectedForResurvey' ? 'SurveyPending' : 'NotFeasible';
      final nextReports = w.surveyReports
          .map((r) => r.id == pending.id
              ? SurveyReportModel(
                  id: r.id,
                  version: r.version,
                  distanceMeters: r.distanceMeters,
                  distanceOk: r.distanceOk,
                  serverAvailable: r.serverAvailable,
                  landlineFeasible: r.landlineFeasible,
                  recommendedProductId: r.recommendedProductId,
                  recommendedProductName: r.recommendedProductName,
                  proposedEquipmentFee: r.proposedEquipmentFee,
                  proposedInstallationFee: r.proposedInstallationFee,
                  siteNotes: r.siteNotes,
                  attachmentDocumentId: r.attachmentDocumentId,
                  attachmentFileName: r.attachmentFileName,
                  surveyedBy: r.surveyedBy,
                  surveyedAt: r.surveyedAt,
                  decision: decision,
                  reviewedBy: _session.username ?? 'techlead.demo',
                  reviewedAt: nowLabel,
                  reviewNote: reviewNote?.trim(),
                  approvedEquipmentFee: 0,
                  approvedMaterialFee: 0,
                  approvedInstallationFee: 0,
                  approvedSubtotal: 0,
                  taxRate: r.taxRate,
                  taxAmount: 0,
                  approvedAdditionalTotal: 0,
                  materials: r.materials,
                )
              : r)
          .toList();
      final updated = _copyWorkflow(
        w,
        order: _copyOrder(w.order, status: nextStatus),
        surveyReports: nextReports,
      );
      _saveWorkflow(idx, updated);
      return updated;
    }

    final overrideMap = {for (final m in materials) m.id: m};
    final updatedMaterials = pending.materials.map((m) {
      final ov = overrideMap[m.id];
      if (ov == null) return m;
      return SurveyMaterialItemModel(
        id: m.id,
        itemName: m.itemName,
        unit: m.unit,
        quantity: m.quantity,
        unitPrice: m.unitPrice,
        approvedQuantity: ov.approvedQuantity,
        approvedUnitPrice: ov.approvedUnitPrice,
        note: m.note,
      );
    }).toList();

    final matTotal = roundUsd(
      updatedMaterials.fold<double>(
        0.0,
        (sum, m) => sum + m.approvedTotal,
      ),
    );
    final subtotal = roundUsd(
      approvedEquipmentFee + matTotal + approvedInstallationFee,
    );
    final tax = computeNexusServiceTax(subtotal);
    final total = roundUsd(subtotal + tax);

    final nextReports = w.surveyReports
        .map((r) => r.id == pending.id
            ? SurveyReportModel(
                id: r.id,
                version: r.version,
                distanceMeters: r.distanceMeters,
                distanceOk: r.distanceOk,
                serverAvailable: r.serverAvailable,
                landlineFeasible: r.landlineFeasible,
                recommendedProductId: r.recommendedProductId,
                recommendedProductName: r.recommendedProductName,
                proposedEquipmentFee: r.proposedEquipmentFee,
                proposedInstallationFee: r.proposedInstallationFee,
                siteNotes: r.siteNotes,
                attachmentDocumentId: r.attachmentDocumentId,
                attachmentFileName: r.attachmentFileName,
                surveyedBy: r.surveyedBy,
                surveyedAt: r.surveyedAt,
                decision: 'Approved',
                reviewedBy: _session.username ?? 'techlead.demo',
                reviewedAt: nowLabel,
                reviewNote: reviewNote?.trim(),
                approvedEquipmentFee: approvedEquipmentFee,
                approvedMaterialFee: matTotal,
                approvedInstallationFee: approvedInstallationFee,
                approvedSubtotal: subtotal,
                taxRate: kNexusServiceTaxRate,
                taxAmount: tax,
                approvedAdditionalTotal: total,
                materials: updatedMaterials,
              )
            : r)
        .toList();

    final updated = _copyWorkflow(
      w,
      order: _copyOrder(
        w.order,
        status: 'PendingFinalBilling',
        additionalChargeTotal: total,
      ),
      additionalChargeSubtotal: subtotal,
      additionalChargeTax: tax,
      additionalChargeTotal: total,
      additionalChargeRemaining: (total - w.additionalChargePaid).clamp(0.0, total),
      surveyReports: nextReports,
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> submitFinalPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    String? note,
    String? operationId,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'PendingFinalBilling') {
      throw const NexusApiException(
        409,
        'Stage 2 payment can only be submitted while the order is in PendingFinalBilling.',
      );
    }
    if (w.pendingStage2Payment != null) {
      throw const NexusApiException(
        409,
        'A Stage 2 payment submission is already pending Billing confirmation.',
      );
    }
    final remaining = w.additionalChargeRemaining;
    if ((amount - remaining).abs() > 0.005) {
      throw NexusApiException(
        400,
        'Stage 2 payment must match the remaining post-survey charge (\$${remaining.toStringAsFixed(2)}).',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final payment = OrderStagePaymentModel(
      id: ++_nextId,
      stage: 'InstallationAdjustment',
      status: 'PendingBilling',
      operationId: operationId ?? generateOperationId('ADJ'),
      amount: amount,
      method: remaining == 0 ? 'NoCharge' : method,
      reference: reference.trim(),
      note: note?.trim() ?? '',
      submittedBy: _session.username ?? 'retail.demo',
      submittedAt: nowLabel,
    );
    final updated = _copyWorkflow(
      w,
      stagePayments: [...w.stagePayments, payment],
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> confirmFinalPayment(
    String code, {
    String? note,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'PendingFinalBilling') {
      throw const NexusApiException(
        409,
        'Final payment confirmation is only allowed in PendingFinalBilling.',
      );
    }
    final pending = w.pendingStage2Payment;
    if (pending == null && w.additionalChargeRemaining > 0) {
      throw const NexusApiException(
        409,
        'Submit Stage 2 payment before Billing confirmation.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final confirmedAmount = pending?.amount ?? 0.0;
    final nextPayments = pending == null
        ? [
            ...w.stagePayments,
            OrderStagePaymentModel(
              id: ++_nextId,
              stage: 'InstallationAdjustment',
              status: 'Confirmed',
              operationId: generateOperationId('ADJ'),
              amount: 0,
              method: 'NoCharge',
              reference: 'ZERO-${w.code}',
              note: note?.trim() ?? 'No additional post-survey charges required.',
              submittedBy: _session.username ?? 'billing.demo',
              submittedAt: nowLabel,
              confirmedBy: _session.username ?? 'billing.demo',
              confirmedAt: nowLabel,
            ),
          ]
        : w.stagePayments
            .map((p) => p.id == pending.id
                ? OrderStagePaymentModel(
                    id: p.id,
                    stage: p.stage,
                    status: 'Confirmed',
                    operationId: p.operationId,
                    amount: p.amount,
                    method: p.method,
                    reference: p.reference,
                    note: p.note,
                    submittedBy: p.submittedBy,
                    submittedAt: p.submittedAt,
                    confirmedBy: _session.username ?? 'billing.demo',
                    confirmedAt: nowLabel,
                  )
                : p)
            .toList();

    final nextPaid = w.additionalChargePaid + confirmedAmount;
    final updated = _copyWorkflow(
      w,
      order: _copyOrder(
        w.order,
        status: 'ReadyForInstallation',
        additionalChargePaid: nextPaid,
      ),
      additionalChargePaid: nextPaid,
      additionalChargeRemaining:
          (w.additionalChargeTotal - nextPaid).clamp(0.0, w.additionalChargeTotal),
      stagePayments: nextPayments,
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> rejectFinalPayment(
    String code, {
    required String reason,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    final pending = w.pendingStage2Payment;
    if (pending == null) {
      throw const NexusApiException(
        409,
        'No pending Stage 2 payment submission found to reject.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final nextPayments = w.stagePayments
        .map((p) => p.id == pending.id
            ? OrderStagePaymentModel(
                id: p.id,
                stage: p.stage,
                status: 'Rejected',
                operationId: p.operationId,
                amount: p.amount,
                method: p.method,
                reference: p.reference,
                note: p.note,
                submittedBy: p.submittedBy,
                submittedAt: p.submittedAt,
                confirmedBy: _session.username ?? 'billing.demo',
                confirmedAt: nowLabel,
                rejectionReason: reason.trim(),
              )
            : p)
        .toList();
    final updated = _copyWorkflow(w, stagePayments: nextPayments);
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> refundFinalPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'Cancelled' && w.status != 'NotFeasible') {
      throw const NexusApiException(
        409,
        'Refund Stage 2 charges only after cancellation or non-feasibility.',
      );
    }
    final refundable = w.additionalChargePaid - w.additionalChargeRefunded;
    if (amount <= 0 || amount > refundable) {
      throw NexusApiException(
        409,
        'Refund exceeds refundable Stage 2 balance (\$${refundable.toStringAsFixed(2)}).',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final nextRefunded = w.additionalChargeRefunded + amount;
    final nextPayments = w.stagePayments
        .map((p) => (p.stage == 'InstallationAdjustment' && p.status == 'Confirmed')
            ? OrderStagePaymentModel(
                id: p.id,
                stage: p.stage,
                status: (p.refundedAmount + amount) >= p.amount
                    ? 'Refunded'
                    : p.status,
                operationId: p.operationId,
                amount: p.amount,
                method: p.method,
                reference: p.reference,
                note: p.note,
                submittedBy: p.submittedBy,
                submittedAt: p.submittedAt,
                confirmedBy: p.confirmedBy,
                confirmedAt: p.confirmedAt,
                refundedAmount: p.refundedAmount + amount,
                refundedAt: nowLabel,
                refundedBy: _session.username ?? 'billing.demo',
                refundReference: reference.trim(),
                refundNote: note.trim(),
              )
            : p)
        .toList();
    final updated = _copyWorkflow(
      w,
      additionalChargeRefunded: nextRefunded,
      stagePayments: nextPayments,
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> submitInstallationReport(
    String code, {
    int? assignedProductId,
    String? serialNumber,
    int? equipmentQuantity,
    String? portOrLineCode,
    required bool signalTestPassed,
    int? measuredSpeedKbps,
    String? signalNote,
    required String customerRepresentative,
    required bool customerAccepted,
    String? handoverNote,
    List<InstallationMaterialDraft> materials = const [],
    Uint8List? attachmentBytes,
    String? attachmentFileName,
    String? attachmentContentType,
  }) async {
    if (equipmentQuantity != null &&
        (equipmentQuantity <= 0 || equipmentQuantity > 10000)) {
      throw const NexusApiException(
        400,
        'Equipment quantity must be between 1 and 10,000.',
      );
    }
    if (!signalTestPassed) {
      throw const NexusApiException(
        400,
        'Signal test must pass before submitting the installation report.',
      );
    }
    if (!customerAccepted) {
      throw const NexusApiException(
        400,
        'Customer handover acceptance is required before submitting the installation report.',
      );
    }
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    if (w.status != 'ReadyForInstallation') {
      throw const NexusApiException(
        409,
        'Installation reports can only be submitted when the order is ReadyForInstallation.',
      );
    }
    int? docId;
    if (attachmentBytes != null && attachmentBytes.isNotEmpty) {
      docId = _nextDocId++;
      _documents[docId] = attachmentBytes;
    }
    final approvedSurvey = w.surveyReports
        .where((r) => r.decision == 'Approved')
        .lastOrNull;
    final int? prodId;
    if (w.requestedProductId != null) {
      if (assignedProductId != null &&
          assignedProductId != w.requestedProductId) {
        throw const NexusApiException(
          400,
          'Installed equipment must match the router locked on the service order.',
        );
      }
      prodId = w.requestedProductId;
    } else {
      prodId = assignedProductId ?? approvedSurvey?.recommendedProductId;
    }
    final orderQty = w.connectionCount < 1 ? 1 : w.connectionCount;
    final int resolvedQty;
    if (w.requestedProductId != null) {
      if (equipmentQuantity != null && equipmentQuantity != orderQty) {
        throw NexusApiException(
          400,
          'Installed equipment quantity must match the order\'s $orderQty connection line(s).',
        );
      }
      resolvedQty = orderQty;
    } else {
      resolvedQty = equipmentQuantity ?? orderQty;
    }
    final prodName = prodId == null
        ? null
        : _equipment.where((e) => e.id == prodId).firstOrNull?.name;
    final report = InstallationReportModel(
      id: ++_nextId,
      version: w.installationReports.length + 1,
      assignedProductId: prodId,
      assignedProductName: prodName,
      serialNumber: serialNumber?.trim(),
      equipmentQuantity: resolvedQty,
      portOrLineCode: portOrLineCode?.trim(),
      signalTestPassed: signalTestPassed,
      measuredSpeedKbps: measuredSpeedKbps,
      signalNote: signalNote?.trim() ?? '',
      customerRepresentative: customerRepresentative.trim(),
      customerAccepted: customerAccepted,
      handoverNote: handoverNote?.trim() ?? '',
      attachmentDocumentId: docId,
      attachmentFileName: attachmentFileName,
      installedBy: _session.username ?? 'technical.demo',
      installedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      decision: 'Pending',
      materials: materials
          .map(
            (m) => InstallationMaterialItemModel(
              id: ++_nextId,
              itemName: m.itemName.trim(),
              unit: m.unit.trim().isEmpty ? 'unit' : m.unit.trim(),
              quantity: m.quantity,
              note: m.note?.trim(),
            ),
          )
          .toList(),
    );
    final updated = _copyWorkflow(
      w,
      order: _copyOrder(w.order, status: 'InstallationSubmitted'),
      installationReports: [...w.installationReports, report],
    );
    _saveWorkflow(idx, updated);
    return updated;
  }

  @override
  Future<OrderWorkflowModel> reviewInstallationReport(
    String code, {
    required String decision,
    String? reviewNote,
  }) async {
    final idx = _findWorkflowIndex(code);
    final w = _workflowOrders[idx];
    final pending =
        w.installationReports.where((r) => r.decision == 'Pending').lastOrNull;
    if (w.status != 'InstallationSubmitted' || pending == null) {
      throw const NexusApiException(
        409,
        'No pending Installation Report found for Tech Lead acceptance.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    if (decision == 'RejectedForRework') {
      final nextReports = w.installationReports
          .map((r) => r.id == pending.id
              ? InstallationReportModel(
                  id: r.id,
                  version: r.version,
                  assignedProductId: r.assignedProductId,
                  assignedProductName: r.assignedProductName,
                  serialNumber: r.serialNumber,
                  equipmentQuantity: r.equipmentQuantity,
                  portOrLineCode: r.portOrLineCode,
                  signalTestPassed: r.signalTestPassed,
                  measuredSpeedKbps: r.measuredSpeedKbps,
                  signalNote: r.signalNote,
                  customerRepresentative: r.customerRepresentative,
                  customerAccepted: r.customerAccepted,
                  handoverNote: r.handoverNote,
                  attachmentDocumentId: r.attachmentDocumentId,
                  attachmentFileName: r.attachmentFileName,
                  installedBy: r.installedBy,
                  installedAt: r.installedAt,
                  decision: 'RejectedForRework',
                  reviewedBy: _session.username ?? 'techlead.demo',
                  reviewedAt: nowLabel,
                  reviewNote: reviewNote?.trim(),
                  materials: r.materials,
                )
              : r)
          .toList();
      final updated = _copyWorkflow(
        w,
        order: _copyOrder(w.order, status: 'ReadyForInstallation'),
        installationReports: nextReports,
      );
      _saveWorkflow(idx, updated);
      return updated;
    }

    final accId =
        '${w.serviceType.code}${w.cityCode}${w.code.substring(1).padLeft(12, '0')}';
    final nextReports = w.installationReports
        .map((r) => r.id == pending.id
            ? InstallationReportModel(
                id: r.id,
                version: r.version,
                assignedProductId: r.assignedProductId,
                assignedProductName: r.assignedProductName,
                serialNumber: r.serialNumber,
                equipmentQuantity: r.equipmentQuantity,
                portOrLineCode: r.portOrLineCode,
                signalTestPassed: r.signalTestPassed,
                measuredSpeedKbps: r.measuredSpeedKbps,
                signalNote: r.signalNote,
                customerRepresentative: r.customerRepresentative,
                customerAccepted: r.customerAccepted,
                handoverNote: r.handoverNote,
                attachmentDocumentId: r.attachmentDocumentId,
                attachmentFileName: r.attachmentFileName,
                installedBy: r.installedBy,
                installedAt: r.installedAt,
                decision: 'Approved',
                reviewedBy: _session.username ?? 'techlead.demo',
                reviewedAt: nowLabel,
                reviewNote: reviewNote?.trim(),
                materials: r.materials,
              )
            : r)
        .toList();
    final updated = _copyWorkflow(
      w,
      order: _copyOrder(
        w.order,
        status: 'Connected',
        accountId: accId,
        activatedAt: nowLabel,
        assignedProductId: pending.assignedProductId,
        assignedProductName: pending.assignedProductName,
      ),
      installationReports: nextReports,
    );
    _saveWorkflow(idx, updated);
    final conn = ConnectionModel(
      id: ++_nextId,
      accountId: accId,
      orderCode: w.code,
      customerName: w.customerName,
      customerPhone: w.customerPhone,
      cityCode: w.cityCode,
      planName: w.planName,
      type: w.serviceType,
      status: 'Active',
      activatedAt: nowLabel,
      equipmentName: pending.assignedProductName ?? 'Provisioned Equipment',
      connectionCount: w.connectionCount,
      depositHeld: w.depositCollected,
      refundStatus: 'Held',
    );
    _connections.insert(0, conn);
    _syncDepositFromWorkflow(
      updated,
      accountId: accId,
      connectionStatus: 'Active',
    );
    return updated;
  }

  @override
  Future<Uint8List> fetchDocumentBytes(int documentId) async =>
      _documents[documentId] ?? kMockPngBytes;

  // --- Technical Connections Lifecycle ---

  DateTime? _parseSearchDateUtc(String value, String paramName) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final dateOnlyMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (dateOnlyMatch != null) {
      return DateTime.utc(
        int.parse(dateOnlyMatch.group(1)!),
        int.parse(dateOnlyMatch.group(2)!),
        int.parse(dateOnlyMatch.group(3)!),
      );
    }
    var parsed = DateTime.tryParse(trimmed);
    if (parsed == null && trimmed.endsWith(' UTC')) {
      final body =
          trimmed.substring(0, trimmed.length - 4).replaceFirst(' ', 'T');
      final normalized = body.length == 16 ? '$body:00Z' : '${body}Z';
      parsed = DateTime.tryParse(normalized);
    }
    if (parsed == null) {
      throw NexusApiException(400, 'Invalid $paramName format.');
    }
    final utc = parsed.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  DateTime? _parseTimestampUtc(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '—') return null;
    var parsed = DateTime.tryParse(trimmed);
    if (parsed == null && trimmed.endsWith(' UTC')) {
      final body =
          trimmed.substring(0, trimmed.length - 4).replaceFirst(' ', 'T');
      final normalized = body.length == 16 ? '$body:00Z' : '${body}Z';
      parsed = DateTime.tryParse(normalized);
    }
    return parsed?.toUtc();
  }

  @override
  Future<List<ConnectionModel>> listConnections({
    String? query,
    String? status,
    String? serviceType,
    String? cityCode,
    bool overdueOnly = false,
    String? fromDate,
    String? toDate,
  }) async {
    final fromUtc = (fromDate != null && fromDate.trim().isNotEmpty)
        ? _parseSearchDateUtc(fromDate, 'fromDate')
        : null;
    final toStartUtc = (toDate != null && toDate.trim().isNotEmpty)
        ? _parseSearchDateUtc(toDate, 'toDate')
        : null;
    if (fromUtc != null && toStartUtc != null && fromUtc.isAfter(toStartUtc)) {
      throw const NexusApiException(400, 'From date cannot be after to date.');
    }
    final toExclusiveUtc = toStartUtc?.add(const Duration(days: 1));
    final rawQ = query?.trim().toLowerCase() ?? '';
    final q = rawQ.length > 120 ? rawQ.substring(0, 120) : rawQ;
    final numericId = int.tryParse(q);
    return _connections.where((c) {
      final matchesOrderId = numericId != null &&
          (_workflowOrders.any(
                (w) => w.order.code == c.orderCode && w.order.requestId == numericId,
              ) ||
              _orders.any(
                (o) => o.code == c.orderCode && o.requestId == numericId,
              ));
      final matchesQ = q.isEmpty ||
          c.accountId.toLowerCase().contains(q) ||
          c.customerName.toLowerCase().contains(q) ||
          c.customerPhone.toLowerCase().contains(q) ||
          c.orderCode.toLowerCase().contains(q) ||
          c.cityCode.toLowerCase().contains(q) ||
          c.planName.toLowerCase().contains(q) ||
          (c.suspendReason?.toLowerCase().contains(q) ?? false) ||
          (c.id != null && c.id.toString().contains(q)) ||
          matchesOrderId;
      final matchesStatus = status == null ||
          status.isEmpty ||
          status.toUpperCase() == 'ALL' ||
          c.status.toLowerCase() == status.toLowerCase();
      final matchesType = serviceType == null ||
          serviceType.isEmpty ||
          serviceType.toUpperCase() == 'ALL' ||
          c.type.code == ServiceType.fromApi(serviceType).code;
      final matchesCity = cityCode == null ||
          cityCode.isEmpty ||
          cityCode.toUpperCase() == 'ALL' ||
          c.cityCode == cityCode;
      final matchesOverdue = !overdueOnly || c.isOverdue;
      var matchesDates = true;
      if (fromUtc != null || toExclusiveUtc != null) {
        final activated = _parseTimestampUtc(c.activatedAt);
        if (activated == null) {
          matchesDates = false;
        } else {
          if (fromUtc != null && activated.isBefore(fromUtc)) {
            matchesDates = false;
          }
          if (toExclusiveUtc != null && !activated.isBefore(toExclusiveUtc)) {
            matchesDates = false;
          }
        }
      }
      return matchesQ &&
          matchesStatus &&
          matchesType &&
          matchesCity &&
          matchesOverdue &&
          matchesDates;
    }).toList();
  }

  void _requireTechLeadForDirectLifecycle() {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    if (_session.nexusRole != NexusRole.techLead) {
      throw const NexusApiException(
        403,
        'Only Tech-Lead can directly suspend, reactivate, or terminate connections.',
      );
    }
  }

  void _ensureConnectionAllowsLifecycleAction(
    ConnectionModel c,
    String action,
  ) {
    switch (action) {
      case 'Suspend':
        if (c.status == 'TemporarilyInactive') {
          throw const NexusApiException(409, 'Connection is already suspended.');
        }
        if (c.status == 'PermanentlyInactive') {
          throw const NexusApiException(
            409,
            'Terminated connection cannot be suspended.',
          );
        }
        if (c.status != 'Active') {
          throw const NexusApiException(
            409,
            'Only active connections can be suspended.',
          );
        }
      case 'Reactivate':
        if (c.status == 'Active') {
          throw const NexusApiException(409, 'Connection is already active.');
        }
        if (c.status == 'PermanentlyInactive') {
          throw const NexusApiException(
            409,
            'Terminated connection cannot be reactivated.',
          );
        }
        if (c.status != 'TemporarilyInactive') {
          throw const NexusApiException(
            409,
            'Only suspended connections can be reactivated.',
          );
        }
      case 'Terminate':
        if (c.status == 'PermanentlyInactive') {
          throw const NexusApiException(
            409,
            'Connection is already terminated.',
          );
        }
    }
  }

  void _syncLifecycleRequestsConnectionStatus(ConnectionModel conn) {
    for (var i = 0; i < _lifecycleRequests.length; i++) {
      final r = _lifecycleRequests[i];
      if ((conn.id != null && r.connectionId == conn.id) ||
          r.accountId == conn.accountId) {
        _lifecycleRequests[i] = ConnectionLifecycleRequestModel(
          id: r.id,
          connectionId: r.connectionId,
          accountId: r.accountId,
          customerName: r.customerName,
          customerPhone: r.customerPhone,
          serviceType: r.serviceType,
          planName: r.planName,
          currentConnectionStatus: conn.status,
          action: r.action,
          reason: r.reason,
          status: r.status,
          requestedAt: r.requestedAt,
          requestedById: r.requestedById,
          requestedByName: r.requestedByName,
          requestedByRole: r.requestedByRole,
          reviewedById: r.reviewedById,
          reviewedByName: r.reviewedByName,
          reviewedAt: r.reviewedAt,
          reviewNote: r.reviewNote,
        );
      }
    }
  }

  void _resolvePendingLifecycleRequestOnDirectAction(
    ConnectionModel conn,
    String directAction,
  ) {
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final reviewer = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    for (var i = 0; i < _lifecycleRequests.length; i++) {
      final r = _lifecycleRequests[i];
      final matchesConn = (conn.id != null && r.connectionId == conn.id) ||
          r.accountId == conn.accountId;
      if (!matchesConn || r.status != 'Pending') continue;
      final sameAction = r.action.toLowerCase() == directAction.toLowerCase();
      _lifecycleRequests[i] = ConnectionLifecycleRequestModel(
        id: r.id,
        connectionId: r.connectionId,
        accountId: r.accountId,
        customerName: r.customerName,
        customerPhone: r.customerPhone,
        serviceType: r.serviceType,
        planName: r.planName,
        currentConnectionStatus: conn.status,
        action: r.action,
        reason: r.reason,
        status: sameAction ? 'Approved' : 'Rejected',
        requestedAt: r.requestedAt,
        requestedById: r.requestedById,
        requestedByName: r.requestedByName,
        requestedByRole: r.requestedByRole,
        reviewedById: reviewer?.id,
        reviewedByName: reviewer?.displayName ?? _session.displayName ?? 'TechLead',
        reviewedAt: nowLabel,
        reviewNote: sameAction
            ? 'Completed directly by Tech Lead.'
            : 'Superseded by direct $directAction action.',
      );
    }
  }

  @override
  Future<ConnectionModel> suspendConnection(
    String accountId, {
    required String reason,
  }) async {
    _requireTechLeadForDirectLifecycle();
    if (reason.trim().isEmpty) {
      throw const NexusApiException(400, 'Enter a valid suspension reason.');
    }
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
    _ensureConnectionAllowsLifecycleAction(c, 'Suspend');
    final updated = ConnectionModel(
      id: c.id,
      accountId: c.accountId,
      orderCode: c.orderCode,
      customerName: c.customerName,
      customerPhone: c.customerPhone,
      cityCode: c.cityCode,
      planName: c.planName,
      type: c.type,
      status: 'TemporarilyInactive',
      activatedAt: c.activatedAt,
      equipmentName: c.equipmentName,
      connectionCount: c.connectionCount,
      depositHeld: c.depositHeld,
      refundStatus: c.refundStatus,
      suspendReason: reason.trim(),
      suspendedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      isOverdue: c.isOverdue,
      overdueAmount: c.overdueAmount,
    );
    _connections[idx] = updated;
    _syncDepositConnectionStatus(updated);
    _resolvePendingLifecycleRequestOnDirectAction(updated, 'Suspend');
    _syncLifecycleRequestsConnectionStatus(updated);
    return updated;
  }

  @override
  Future<ConnectionModel> reactivateConnection(String accountId) async {
    _requireTechLeadForDirectLifecycle();
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
    _ensureConnectionAllowsLifecycleAction(c, 'Reactivate');
    final updated = ConnectionModel(
      id: c.id,
      accountId: c.accountId,
      orderCode: c.orderCode,
      customerName: c.customerName,
      customerPhone: c.customerPhone,
      cityCode: c.cityCode,
      planName: c.planName,
      type: c.type,
      status: 'Active',
      activatedAt: c.activatedAt,
      equipmentName: c.equipmentName,
      connectionCount: c.connectionCount,
      depositHeld: c.depositHeld,
      refundStatus: c.refundStatus,
      isOverdue: c.isOverdue,
      overdueAmount: c.overdueAmount,
    );
    _connections[idx] = updated;
    _syncDepositConnectionStatus(updated);
    _resolvePendingLifecycleRequestOnDirectAction(updated, 'Reactivate');
    _syncLifecycleRequestsConnectionStatus(updated);
    return updated;
  }

  @override
  Future<ConnectionModel> terminateConnection(
    String accountId, {
    String? note,
  }) async {
    _requireTechLeadForDirectLifecycle();
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
    _ensureConnectionAllowsLifecycleAction(c, 'Terminate');
    final updated = ConnectionModel(
      id: c.id,
      accountId: c.accountId,
      orderCode: c.orderCode,
      customerName: c.customerName,
      customerPhone: c.customerPhone,
      cityCode: c.cityCode,
      planName: c.planName,
      type: c.type,
      status: 'PermanentlyInactive',
      activatedAt: c.activatedAt,
      equipmentName: c.equipmentName,
      connectionCount: c.connectionCount,
      depositHeld: c.depositHeld,
      refundStatus: c.depositHeld > 0 ? 'Pending' : 'None',
      terminatedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      isOverdue: c.isOverdue,
      overdueAmount: c.overdueAmount,
    );
    _connections[idx] = updated;
    _syncDepositConnectionStatus(updated);
    _resolvePendingLifecycleRequestOnDirectAction(updated, 'Terminate');
    _syncLifecycleRequestsConnectionStatus(updated);
    return updated;
  }

  // --- Connection Lifecycle Change Requests ---

  @override
  Future<List<ConnectionLifecycleRequestModel>> listLifecycleRequests({
    String? status,
    String? action,
    int? connectionId,
  }) async {
    final normStatus = status?.trim().toLowerCase();
    final normAction = action?.trim().toLowerCase();
    return _lifecycleRequests.where((r) {
      final matchesStatus = normStatus == null ||
          normStatus.isEmpty ||
          normStatus == 'all' ||
          r.status.toLowerCase() == normStatus;
      final matchesAction = normAction == null ||
          normAction.isEmpty ||
          normAction == 'all' ||
          r.action.toLowerCase() == normAction;
      final matchesConn =
          connectionId == null || r.connectionId == connectionId;
      return matchesStatus && matchesAction && matchesConn;
    }).toList();
  }

  @override
  Future<ConnectionLifecycleRequestModel> submitLifecycleRequest({
    required int connectionId,
    required String action,
    String? reason,
  }) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    if (_session.nexusRole != NexusRole.retail &&
        _session.nexusRole != NexusRole.technical &&
        _session.nexusRole != NexusRole.admin) {
      throw const NexusApiException(
        403,
        'Only Retail, Technical, or Admin staff can submit lifecycle change requests.',
      );
    }
    final canonicalAction = switch (action.trim().toUpperCase()) {
      'SUSPEND' => 'Suspend',
      'REACTIVATE' => 'Reactivate',
      'TERMINATE' => 'Terminate',
      _ => throw const NexusApiException(
          400,
          'Action must be Suspend, Reactivate, or Terminate.',
        ),
    };
    final trimmedReason = reason?.trim();
    if (canonicalAction == 'Suspend' &&
        (trimmedReason == null || trimmedReason.isEmpty)) {
      throw const NexusApiException(400, 'Enter a valid suspension reason.');
    }
    if (trimmedReason != null && trimmedReason.length > 500) {
      throw const NexusApiException(
        400,
        'Reason must not exceed 500 characters.',
      );
    }
    final conn =
        _connections.where((c) => c.id == connectionId).firstOrNull;
    if (conn == null) {
      throw const NexusApiException(404, 'Connection does not exist.');
    }
    _ensureConnectionAllowsLifecycleAction(conn, canonicalAction);
    final hasPending = _lifecycleRequests.any(
      (r) => r.connectionId == connectionId && r.status == 'Pending',
    );
    if (hasPending) {
      throw const NexusApiException(
        409,
        'A pending lifecycle request already exists for this connection.',
      );
    }
    final actor = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    final req = ConnectionLifecycleRequestModel(
      id: ++_nextId,
      connectionId: connectionId,
      accountId: conn.accountId,
      customerName: conn.customerName,
      customerPhone: conn.customerPhone,
      serviceType: conn.type.code,
      planName: conn.planName,
      currentConnectionStatus: conn.status,
      action: canonicalAction,
      reason: (trimmedReason == null || trimmedReason.isEmpty)
          ? null
          : trimmedReason,
      status: 'Pending',
      requestedAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      requestedById: actor?.id,
      requestedByName: actor?.displayName ?? _session.displayName ?? 'Staff',
      requestedByRole: actor?.role ?? _session.role,
    );
    _lifecycleRequests.insert(0, req);
    return req;
  }

  @override
  Future<ConnectionLifecycleRequestModel> approveLifecycleRequest(
    int id, {
    String? note,
  }) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    if (_session.nexusRole != NexusRole.techLead &&
        _session.nexusRole != NexusRole.admin) {
      throw const NexusApiException(
        403,
        'Only Tech-Lead or Admin can approve lifecycle requests.',
      );
    }
    final reqIdx = _lifecycleRequests.indexWhere((r) => r.id == id);
    if (reqIdx < 0) {
      throw const NexusApiException(404, 'Lifecycle request not found.');
    }
    final req = _lifecycleRequests[reqIdx];
    if (req.status != 'Pending') {
      throw const NexusApiException(409, 'Request has already been reviewed.');
    }
    final connIdx = _connections.indexWhere(
      (c) => c.id == req.connectionId || c.accountId == req.accountId,
    );
    if (connIdx < 0) {
      throw const NexusApiException(
        404,
        'Associated connection order not found.',
      );
    }
    final c = _connections[connIdx];
    _ensureConnectionAllowsLifecycleAction(c, req.action);
    final reviewNote = note?.trim();
    if (reviewNote != null && reviewNote.length > 500) {
      throw const NexusApiException(
        400,
        'Review note must not exceed 500 characters.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final ConnectionModel updatedConn;
    switch (req.action) {
      case 'Suspend':
        updatedConn = ConnectionModel(
          id: c.id,
          accountId: c.accountId,
          orderCode: c.orderCode,
          customerName: c.customerName,
          customerPhone: c.customerPhone,
          cityCode: c.cityCode,
          planName: c.planName,
          type: c.type,
          status: 'TemporarilyInactive',
          activatedAt: c.activatedAt,
          equipmentName: c.equipmentName,
          connectionCount: c.connectionCount,
          depositHeld: c.depositHeld,
          refundStatus: c.refundStatus,
          suspendReason: (req.reason == null || req.reason!.trim().isEmpty)
              ? 'Suspended'
              : req.reason,
          suspendedAt: nowLabel,
          isOverdue: c.isOverdue,
          overdueAmount: c.overdueAmount,
        );
      case 'Reactivate':
        updatedConn = ConnectionModel(
          id: c.id,
          accountId: c.accountId,
          orderCode: c.orderCode,
          customerName: c.customerName,
          customerPhone: c.customerPhone,
          cityCode: c.cityCode,
          planName: c.planName,
          type: c.type,
          status: 'Active',
          activatedAt: c.activatedAt,
          equipmentName: c.equipmentName,
          connectionCount: c.connectionCount,
          depositHeld: c.depositHeld,
          refundStatus: c.refundStatus,
          isOverdue: c.isOverdue,
          overdueAmount: c.overdueAmount,
        );
      default: // Terminate
        updatedConn = ConnectionModel(
          id: c.id,
          accountId: c.accountId,
          orderCode: c.orderCode,
          customerName: c.customerName,
          customerPhone: c.customerPhone,
          cityCode: c.cityCode,
          planName: c.planName,
          type: c.type,
          status: 'PermanentlyInactive',
          activatedAt: c.activatedAt,
          equipmentName: c.equipmentName,
          connectionCount: c.connectionCount,
          depositHeld: c.depositHeld,
          refundStatus: c.depositHeld > 0 ? 'Pending' : 'None',
          terminatedAt: nowLabel,
          isOverdue: c.isOverdue,
          overdueAmount: c.overdueAmount,
        );
    }
    _connections[connIdx] = updatedConn;
    _syncDepositConnectionStatus(updatedConn);
    final reviewer = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    final updatedReq = ConnectionLifecycleRequestModel(
      id: req.id,
      connectionId: req.connectionId,
      accountId: req.accountId,
      customerName: req.customerName,
      customerPhone: req.customerPhone,
      serviceType: req.serviceType,
      planName: req.planName,
      currentConnectionStatus: updatedConn.status,
      action: req.action,
      reason: req.reason,
      status: 'Approved',
      requestedAt: req.requestedAt,
      requestedById: req.requestedById,
      requestedByName: req.requestedByName,
      requestedByRole: req.requestedByRole,
      reviewedById: reviewer?.id,
      reviewedByName: reviewer?.displayName ?? _session.displayName ?? 'Staff',
      reviewedAt: nowLabel,
      reviewNote: (reviewNote == null || reviewNote.isEmpty) ? null : reviewNote,
    );
    _lifecycleRequests[reqIdx] = updatedReq;
    _syncLifecycleRequestsConnectionStatus(updatedConn);
    return updatedReq;
  }

  @override
  Future<ConnectionLifecycleRequestModel> rejectLifecycleRequest(
    int id, {
    String? note,
  }) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    if (_session.nexusRole != NexusRole.techLead &&
        _session.nexusRole != NexusRole.admin) {
      throw const NexusApiException(
        403,
        'Only Tech-Lead or Admin can reject lifecycle requests.',
      );
    }
    final reqIdx = _lifecycleRequests.indexWhere((r) => r.id == id);
    if (reqIdx < 0) {
      throw const NexusApiException(404, 'Lifecycle request not found.');
    }
    final req = _lifecycleRequests[reqIdx];
    if (req.status != 'Pending') {
      throw const NexusApiException(409, 'Request has already been reviewed.');
    }
    final reviewNote = note?.trim();
    if (reviewNote != null && reviewNote.length > 500) {
      throw const NexusApiException(
        400,
        'Review note must not exceed 500 characters.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final reviewer = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    final updatedReq = ConnectionLifecycleRequestModel(
      id: req.id,
      connectionId: req.connectionId,
      accountId: req.accountId,
      customerName: req.customerName,
      customerPhone: req.customerPhone,
      serviceType: req.serviceType,
      planName: req.planName,
      currentConnectionStatus: req.currentConnectionStatus,
      action: req.action,
      reason: req.reason,
      status: 'Rejected',
      requestedAt: req.requestedAt,
      requestedById: req.requestedById,
      requestedByName: req.requestedByName,
      requestedByRole: req.requestedByRole,
      reviewedById: reviewer?.id,
      reviewedByName: reviewer?.displayName ?? _session.displayName ?? 'Staff',
      reviewedAt: nowLabel,
      reviewNote: (reviewNote == null || reviewNote.isEmpty) ? null : reviewNote,
    );
    _lifecycleRequests[reqIdx] = updatedReq;
    return updatedReq;
  }

  // --- Retail ---

  @override
  Future<List<CustomerModel>> listCustomers({String? query}) async {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return List.of(_customers);
    return _customers
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            c.code.toLowerCase().contains(q) ||
            c.phone.toLowerCase().contains(q))
        .toList();
  }

  String? _normalizeCustomerType(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final canonical = _canonicalCustomerTypes[raw.trim().toLowerCase()];
    if (canonical == null) {
      throw const NexusApiException(
        400,
        'Customer type must be Individual, Corporate, Enterprise, or Government.',
      );
    }
    return canonical;
  }

  void _ensureIndividualPhoneUnique(
    String phone,
    String? customerType, {
    int? excludeCustomerId,
  }) {
    if ((customerType ?? '').trim().toLowerCase() != 'individual') return;
    final cleanPhone = phone.trim();
    final duplicate = _customers.any(
      (c) =>
          (excludeCustomerId == null || c.id != excludeCustomerId) &&
          c.customerType.trim().toLowerCase() == 'individual' &&
          c.phone.trim() == cleanPhone,
    );
    if (duplicate) {
      throw NexusApiException(
        409,
        "This phone number ('$cleanPhone') is already registered to another Individual customer.",
      );
    }
  }

  @override
  Future<CustomerModel> createCustomer({
    required String name,
    required String phone,
    required String address,
    required String cityCode,
    String? taxId,
    String? email,
    String? contactPerson,
    String? customerType,
    String? status,
    bool createPortalLogin = false,
  }) async {
    final resolvedStatus =
        (status != null && status.trim().isNotEmpty) ? status.trim() : 'ACTIVE';
    if (createPortalLogin && resolvedStatus.toUpperCase() == 'SUSPENDED') {
      throw const NexusApiException(
        409,
        'Cannot create an active portal login for a suspended customer.',
      );
    }
    final cleanPhone = phone.trim();
    final resolvedType = _normalizeCustomerType(customerType) ?? 'Corporate';
    _ensureIndividualPhoneUnique(cleanPhone, resolvedType);
    final id = _customers.isEmpty
        ? 1
        : _customers.map((c) => c.id).reduce((a, b) => a > b ? a : b) + 1;
    final code = 'CUS-${id.toString().padLeft(6, '0')}';

    String? portalUsername;
    String? tempPassword;
    if (createPortalLogin) {
      portalUsername = _allocateMockPortalUsername(name, cleanPhone);
      tempPassword = _generateMockTemporaryPassword();
      _portalPasswords[portalUsername.toLowerCase()] = tempPassword;
    }

    final stored = CustomerModel(
      id: id,
      code: code,
      name: name.trim(),
      phone: cleanPhone,
      address: address.trim(),
      cityCode: cityCode.trim(),
      email: email?.trim() ?? '',
      customerType: resolvedType,
      status: resolvedStatus,
      taxId: taxId?.trim(),
      contactPerson: contactPerson?.trim(),
      portalUsername: portalUsername,
      portalPasswordChangedByUser: false,
    );
    _customers.insert(0, stored);
    if (tempPassword == null) {
      return stored;
    }
    return CustomerModel(
      id: stored.id,
      code: stored.code,
      name: stored.name,
      phone: stored.phone,
      address: stored.address,
      cityCode: stored.cityCode,
      email: stored.email,
      customerType: stored.customerType,
      status: stored.status,
      taxId: stored.taxId,
      contactPerson: stored.contactPerson,
      portalUsername: stored.portalUsername,
      portalPasswordChangedByUser: stored.portalPasswordChangedByUser,
      temporaryPassword: tempPassword,
    );
  }

  @override
  Future<CustomerModel> updateCustomer(
    int id, {
    required String name,
    required String phone,
    required String address,
    required String cityCode,
    String? taxId,
    String? email,
    String? contactPerson,
    String? customerType,
    String? status,
  }) async {
    final idx = _customers.indexWhere((c) => c.id == id);
    if (idx < 0) throw const NexusApiException(404, 'Customer not found.');
    final prev = _customers[idx];
    final cleanPhone = phone.trim();
    final resolvedType = _normalizeCustomerType(customerType) ??
        _canonicalCustomerTypes[prev.customerType.trim().toLowerCase()] ??
        'Corporate';
    _ensureIndividualPhoneUnique(
      cleanPhone,
      resolvedType,
      excludeCustomerId: prev.id,
    );
    final updated = CustomerModel(
      id: prev.id,
      code: prev.code,
      name: name.trim(),
      phone: cleanPhone,
      address: address.trim(),
      cityCode: cityCode.trim(),
      email: email?.trim() ?? '',
      customerType: resolvedType,
      status: status?.trim() ?? prev.status,
      taxId: taxId?.trim(),
      contactPerson: contactPerson?.trim(),
      portalUsername: prev.portalUsername,
      portalPasswordChangedByUser: prev.portalPasswordChangedByUser,
    );
    _customers[idx] = updated;
    if (updated.id == _customerProfile.id) {
      _customerProfile = CustomerProfileModel(
        id: updated.id,
        code: updated.code,
        name: updated.name,
        phone: updated.phone,
        address: updated.address,
        cityCode: updated.cityCode,
        taxId: updated.taxId,
        email: updated.email.isEmpty ? null : updated.email,
        contactPerson: updated.contactPerson,
        customerType: updated.customerType,
        status: updated.status,
        username: _customerProfile.username,
        active: _customerProfile.active,
      );
    }
    return updated;
  }

  @override
  Future<CustomerPortalLoginModel> provisionCustomerPortalLogin(
    int customerId,
  ) async {
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Customer not found.');
    }
    final customer = _customers[idx];
    if (customer.status.toUpperCase() == 'SUSPENDED') {
      throw const NexusApiException(
        409,
        'Cannot create a portal login for a suspended customer.',
      );
    }
    if (customer.portalUsername != null &&
        customer.portalUsername!.trim().isNotEmpty) {
      throw const NexusApiException(
        409,
        'This customer already has a portal login.',
      );
    }
    final username = _allocateMockPortalUsername(customer.name, customer.phone);
    final tempPassword = _generateMockTemporaryPassword();
    _portalPasswords[username.toLowerCase()] = tempPassword;
    _customers[idx] = CustomerModel(
      id: customer.id,
      code: customer.code,
      name: customer.name,
      phone: customer.phone,
      address: customer.address,
      cityCode: customer.cityCode,
      email: customer.email,
      customerType: customer.customerType,
      status: customer.status,
      taxId: customer.taxId,
      contactPerson: customer.contactPerson,
      portalUsername: username,
      portalPasswordChangedByUser: false,
    );
    return CustomerPortalLoginModel(
      customerId: customer.id,
      customerCode: customer.code,
      username: username,
      temporaryPassword: tempPassword,
    );
  }

  @override
  Future<CustomerPortalLoginModel> resetCustomerPortalPassword(
    int customerId,
  ) async {
    final idx = _customers.indexWhere((c) => c.id == customerId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Customer not found.');
    }
    final customer = _customers[idx];
    if (customer.status.toUpperCase() == 'SUSPENDED') {
      throw const NexusApiException(
        409,
        'Cannot reset portal password for a suspended customer.',
      );
    }
    final username = customer.portalUsername?.trim();
    if (username == null || username.isEmpty) {
      throw const NexusApiException(
        404,
        'This customer does not have a portal login yet.',
      );
    }
    if (_session.nexusRole == NexusRole.retail &&
        customer.portalPasswordChangedByUser) {
      throw const NexusApiException(
        403,
        'This customer has already set their own password. Only an Admin can reset it.',
      );
    }
    final tempPassword = _generateMockTemporaryPassword();
    final lowerUser = username.toLowerCase();
    _portalPasswords[lowerUser] = tempPassword;
    _customers[idx] = CustomerModel(
      id: customer.id,
      code: customer.code,
      name: customer.name,
      phone: customer.phone,
      address: customer.address,
      cityCode: customer.cityCode,
      email: customer.email,
      customerType: customer.customerType,
      status: customer.status,
      taxId: customer.taxId,
      contactPerson: customer.contactPerson,
      portalUsername: username,
      portalPasswordChangedByUser: false,
    );
    final targetActorKey = '${NexusRole.customer.shortLabel}:$lowerUser';
    _pushTokens.removeWhere((_, entry) => entry.actorKey == targetActorKey);
    return CustomerPortalLoginModel(
      customerId: customer.id,
      customerCode: customer.code,
      username: username,
      temporaryPassword: tempPassword,
    );
  }

  static const Map<String, String> _asciiFoldMap = <String, String>{
    'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
    'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
    'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
    'ä': 'a', 'å': 'a',
    'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
    'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
    'ë': 'e',
    'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i', 'î': 'i', 'ï': 'i',
    'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
    'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
    'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
    'ö': 'o', 'ø': 'o',
    'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
    'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
    'û': 'u', 'ü': 'u',
    'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ÿ': 'y',
    'đ': 'd', 'ñ': 'n', 'ç': 'c',
  };

  bool _isReservedCustomerUsername(String value) =>
      RegExp(r'^cus-[0-9]+$', caseSensitive: false).hasMatch(value.trim());

  bool _isUsernameTaken(String candidate) {
    final lower = candidate.toLowerCase();
    return _employees.any((e) => e.username.toLowerCase() == lower) ||
        _customers.any(
          (c) => c.portalUsername?.trim().toLowerCase() == lower,
        ) ||
        _portalPasswords.containsKey(lower);
  }

  String _extractPhoneLastDigits(String phone, int count) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '0000';
    return digits.length >= count
        ? digits.substring(digits.length - count)
        : digits.padLeft(count, '0');
  }

  String _buildMockBaseUsername(String name, String phone) {
    final lower = name.trim().toLowerCase();
    final sb = StringBuffer();
    var lastWasDot = true;
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      final folded = _asciiFoldMap[ch] ?? ch;
      final code = folded.codeUnitAt(0);
      final isAsciiAlphaNum =
          (code >= 97 && code <= 122) || (code >= 48 && code <= 57);
      if (isAsciiAlphaNum) {
        sb.write(folded);
        lastWasDot = false;
      } else if (!lastWasDot) {
        sb.write('.');
        lastWasDot = true;
      }
    }
    var slug = sb.toString().replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (slug.length < 3) {
      final digits = _extractPhoneLastDigits(phone, 4);
      slug = slug.isNotEmpty ? '$slug.$digits' : 'member.$digits';
    }
    if (_isReservedCustomerUsername(slug)) {
      slug = 'member.$slug';
    }
    if (slug.length > 32) {
      slug = slug.substring(0, 32).replaceAll(RegExp(r'\.+$'), '');
    }
    if (slug.length < 3) {
      slug = 'member.${_extractPhoneLastDigits(phone, 4)}';
    }
    if (_isReservedCustomerUsername(slug)) {
      slug = 'u.$slug';
    }
    return slug;
  }

  String _allocateMockPortalUsername(String name, String phone) {
    final baseSlug = _buildMockBaseUsername(name, phone);
    if (!_isUsernameTaken(baseSlug)) return baseSlug;
    for (var attempt = 1; attempt <= 9; attempt++) {
      final suffix = (attempt + 1).toString();
      final maxPrefix = 40 - 1 - suffix.length;
      final prefix = baseSlug.length > maxPrefix
          ? baseSlug.substring(0, maxPrefix).replaceAll(RegExp(r'\.+$'), '')
          : baseSlug;
      final candidate = '${prefix.isEmpty ? 'member' : prefix}.$suffix';
      if (!_isUsernameTaken(candidate)) return candidate;
    }
    const alphabet = 'abcdefghijkmnopqrstuvwxyz0123456789';
    final suffix = List.generate(
      6,
      (_) => alphabet[_credentialRandom.nextInt(alphabet.length)],
    ).join();
    final maxPrefix = 40 - 1 - suffix.length;
    final prefix = baseSlug.length > maxPrefix
        ? baseSlug.substring(0, maxPrefix).replaceAll(RegExp(r'\.+$'), '')
        : baseSlug;
    return '${prefix.isEmpty ? 'member' : prefix}.$suffix';
  }

  String _generateMockTemporaryPassword({int length = 14}) {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const symbols = '!@#\$%&*';
    const all = '$upper$lower$digits$symbols';
    final chars = <String>[
      upper[_credentialRandom.nextInt(upper.length)],
      lower[_credentialRandom.nextInt(lower.length)],
      digits[_credentialRandom.nextInt(digits.length)],
      symbols[_credentialRandom.nextInt(symbols.length)],
      for (var i = 4; i < length; i++)
        all[_credentialRandom.nextInt(all.length)],
    ];
    for (var i = chars.length - 1; i > 0; i--) {
      final j = _credentialRandom.nextInt(i + 1);
      final tmp = chars[i];
      chars[i] = chars[j];
      chars[j] = tmp;
    }
    return chars.join();
  }

  @override
  Future<List<ServiceRequestModel>> listPendingRequests() async =>
      List.of(_requests);

  @override
  Future<ServiceRequestModel> createRequest({
    required int customerId,
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    int? requestedProductId,
  }) async {
    final customer = _customers.firstWhere(
      (c) => c.id == customerId,
      orElse: () =>
          throw const NexusApiException(400, 'Select an active customer.'),
    );
    final plan = _plans.firstWhere(
      (p) => p.id == planId,
      orElse: () => throw const NexusApiException(400, 'Select an active plan.'),
    );
    final prod = requestedProductId == null
        ? null
        : _equipment.where((e) => e.id == requestedProductId).firstOrNull;
    final req = ServiceRequestModel(
      id: 100 + _requests.length + 1,
      customerId: customer.id,
      customerName: customer.name,
      customerPhone: customer.phone,
      planId: plan.id,
      planName: plan.name,
      type: plan.type,
      cityCode: customer.cityCode,
      address: customer.address,
      hasNexusLandline: plan.type == ServiceType.dialUp && hasNexusLandline,
      price: plan.price,
      connectionCount: connectionCount,
      createdAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      requestedProductId: prod?.id,
      requestedProductName: prod?.name,
    );
    _requests.insert(0, req);
    return req;
  }

  @override
  Future<OrderModel> confirmRequest(int requestId) async {
    final idx = _requests.indexWhere((r) => r.id == requestId);
    if (idx < 0) throw const NexusApiException(404, 'Request not found.');
    final req = _requests.removeAt(idx);
    final serial = (_orders.length + 20).toString().padLeft(10, '0');
    final code = '${req.type.code}$serial';
    final customer = _customers.firstWhere(
      (c) => c.id == req.customerId,
      orElse: () => _customers.first,
    );
    final discount = bulkDepositDiscountPercent(req.connectionCount);
    final grossDep = req.type.standardDeposit * req.connectionCount;
    final reqDep = grossDep * (100 - discount) / 100.0;
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());

    final order = OrderModel(
      code: code,
      requestId: req.id,
      status: 'Pending',
      customerName: req.customerName,
      customerCode: customer.code,
      customerPhone: req.customerPhone,
      cityCode: req.cityCode,
      address: req.address,
      planName: req.planName,
      type: req.type,
      connectionCount: req.connectionCount,
      snapshotPrice: req.price,
      hasNexusLandline: req.hasNexusLandline,
      createdAt: nowLabel,
      depositStatus: reqDep == 0 ? 'Waived' : 'Uncollected',
      depositCollected: 0,
      depositRequired: reqDep,
      bulkDiscountPercent: discount,
      requestedProductId: req.requestedProductId,
      requestedProductName: req.requestedProductName,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: nowLabel,
          actor: _session.username ?? 'retail.demo',
          note:
              'Retail confirmed the request. Awaiting initial security deposit submission.',
        ),
      ],
    );
    final wf = OrderWorkflowModel(
      order: order,
      depositRequired: reqDep,
      depositCollected: 0,
      depositRefunded: 0,
      depositStatus: reqDep == 0 ? 'Waived' : 'Uncollected',
      additionalChargeSubtotal: 0,
      additionalChargeTax: 0,
      additionalChargeTotal: 0,
      additionalChargePaid: 0,
      additionalChargeRefunded: 0,
      additionalChargeRemaining: 0,
      requestedProductId: req.requestedProductId,
      requestedProductName: req.requestedProductName,
      stagePayments: const [],
      surveyReports: const [],
      installationReports: const [],
    );
    _orders.insert(0, order);
    _workflowOrders.insert(0, wf);
    _syncDepositFromWorkflow(wf);
    return order;
  }

  @override
  Future<void> deletePendingRequest(int requestId) async {
    final idx = _requests.indexWhere((r) => r.id == requestId);
    if (idx >= 0) {
      _requests.removeAt(idx);
      return;
    }
    if (_orders.any((o) => o.requestId == requestId)) {
      throw const NexusApiException(
        409,
        'Confirmed service requests cannot be deleted. Cancel the order instead.',
      );
    }
    throw const NexusApiException(404, 'Service request not found.');
  }

  @override
  Future<OrderModel> createWalkInOrder({
    required int customerId,
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    int? requestedProductId,
  }) async {
    final customer = _customers.firstWhere(
      (c) => c.id == customerId && c.status.toUpperCase() != 'SUSPENDED',
      orElse: () =>
          throw const NexusApiException(400, 'Select an active customer.'),
    );
    final plan = _plans.firstWhere(
      (p) => p.id == planId && p.active,
      orElse: () =>
          throw const NexusApiException(400, 'Select an active service plan.'),
    );
    final count = connectionCount < 1 ? 1 : connectionCount;
    EquipmentModel? prod;
    if (requestedProductId != null) {
      prod = _equipment
          .where((e) => e.id == requestedProductId && e.active)
          .firstOrNull;
      if (prod == null) {
        throw const NexusApiException(
          400,
          'Select an active equipment product.',
        );
      }
      final committed = _committedQuantityForProduct(prod.id);
      final available =
          (prod.quantityInStock - committed).clamp(0, prod.quantityInStock);
      if (available <= 0) {
        throw NexusApiException(
          409,
          "'${prod.name}' is currently out of stock.",
        );
      }
      if (available < count) {
        throw NexusApiException(
          409,
          "Insufficient available stock for '${prod.name}' for $count line(s). Reduce the connection count or replenish stock.",
        );
      }
    }

    final reqId = ++_nextId;
    final serial = (_orders.length + 20).toString().padLeft(10, '0');
    final code = '${plan.type.code}$serial';
    final discount = bulkDepositDiscountPercent(count);
    final grossDep = plan.type.standardDeposit * count;
    final reqDep = grossDep * (100 - discount) / 100.0;
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());

    final order = OrderModel(
      code: code,
      requestId: reqId,
      status: 'Pending',
      customerName: customer.name,
      customerCode: customer.code,
      customerPhone: customer.phone,
      cityCode: customer.cityCode,
      address: customer.address,
      planName: plan.name,
      type: plan.type,
      connectionCount: count,
      snapshotPrice: plan.price,
      hasNexusLandline: plan.type == ServiceType.dialUp && hasNexusLandline,
      createdAt: nowLabel,
      depositStatus: reqDep == 0 ? 'Waived' : 'Uncollected',
      depositCollected: 0,
      depositRequired: reqDep,
      bulkDiscountPercent: discount,
      requestedProductId: prod?.id,
      requestedProductName: prod?.name,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: nowLabel,
          actor: _session.username ?? 'retail.demo',
          note:
              'Retail created and confirmed walk-in order. Awaiting initial security deposit submission.',
        ),
      ],
    );
    final wf = OrderWorkflowModel(
      order: order,
      depositRequired: reqDep,
      depositCollected: 0,
      depositRefunded: 0,
      depositStatus: reqDep == 0 ? 'Waived' : 'Uncollected',
      additionalChargeSubtotal: 0,
      additionalChargeTax: 0,
      additionalChargeTotal: 0,
      additionalChargePaid: 0,
      additionalChargeRefunded: 0,
      additionalChargeRemaining: 0,
      requestedProductId: prod?.id,
      requestedProductName: prod?.name,
      stagePayments: const [],
      surveyReports: const [],
      installationReports: const [],
    );
    _orders.insert(0, order);
    _workflowOrders.insert(0, wf);
    _syncDepositFromWorkflow(wf);
    return order;
  }

  @override
  Future<List<OrderModel>> listOrders({String? code, String? status}) async {
    return _orders.where((o) {
      final q = code?.trim().toLowerCase() ?? '';
      final matchesCode = q.isEmpty || o.code.toLowerCase().contains(q);
      final matchesStatus = status == null ||
          status.trim().isEmpty ||
          o.status.toLowerCase() == status.trim().toLowerCase();
      return matchesCode && matchesStatus;
    }).toList();
  }

  @override
  Future<OrderDetailModel> getOrderDetail(String code) async {
    final order = _orders.firstWhere(
      (o) => o.code == code,
      orElse: () => throw const NexusApiException(404, 'Order not found.'),
    );
    final wf = _workflowOrders.where((w) => w.code == code).firstOrNull;
    return OrderDetailModel(
      order: order,
      history: order.timeline,
      feedback: _feedbackByOrder[code] ?? const [],
      workflow: wf,
    );
  }

  @override
  Future<OrderModel> cancelOrder(String code, {required String reason}) async {
    final idx = _orders.indexWhere((o) => o.code == code);
    if (idx < 0) throw const NexusApiException(404, 'Order not found.');
    final prev = _orders[idx];
    final updated = _copyOrder(
      prev,
      status: 'Cancelled',
      depositStatus: prev.depositCollected > 0 ? 'RefundPending' : 'Closed',
      extraEvent: OrderTimelineEntry(
        status: 'Cancelled',
        at: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
        actor: _session.username ?? 'retail.demo',
        note: reason.trim(),
      ),
    );
    _orders[idx] = updated;
    final wfIdx = _workflowOrders.indexWhere((w) => w.code == code);
    if (wfIdx >= 0) {
      final wf = _copyWorkflow(
        _workflowOrders[wfIdx],
        order: updated,
        depositStatus: updated.depositStatus,
      );
      _workflowOrders[wfIdx] = wf;
      _syncDepositFromWorkflow(wf);
    } else {
      final depIdx = _deposits.indexWhere((d) => d.orderCode == code);
      if (depIdx >= 0) {
        final d = _deposits[depIdx];
        _deposits[depIdx] = DepositLedgerModel(
          orderCode: d.orderCode,
          accountId: d.accountId,
          customerName: d.customerName,
          type: d.type,
          connectionCount: d.connectionCount,
          orderStatus: 'Cancelled',
          grossDeposit: d.grossDeposit,
          bulkDiscountPercent: d.bulkDiscountPercent,
          requiredAmount: d.requiredAmount,
          collectedAmount: d.collectedAmount,
          refundedAmount: d.refundedAmount,
          status: d.balanceHeld > 0 ? 'RefundPending' : 'Closed',
          lastUpdated: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
          connectionStatus: d.connectionStatus,
          transactions: d.transactions,
        );
      }
    }
    return updated;
  }

  @override
  Future<OrderFeedbackItem> submitOrderFeedback(
    String code, {
    required int rating,
    required String comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw const NexusApiException(400, 'Rating must be between 1 and 5.');
    }
    final cleanComment = comment.trim();
    if (cleanComment.isEmpty) {
      throw const NexusApiException(400, 'Feedback comment is required.');
    }
    if (cleanComment.length > 600) {
      throw const NexusApiException(
        400,
        'Feedback comment must be 600 characters or fewer.',
      );
    }
    final normalizedCode = code.trim().toUpperCase();
    final orderIdx = _orders.indexWhere(
      (o) => o.code.toUpperCase() == normalizedCode,
    );
    if (orderIdx < 0) {
      throw const NexusApiException(404, 'Order not found.');
    }
    final target = _orders[orderIdx];
    if (target.status != 'Connected') {
      throw const NexusApiException(
        409,
        'Feedback is available after the connection is active.',
      );
    }
    final item = OrderFeedbackItem(
      id: ++_nextId,
      rating: rating,
      comment: cleanComment,
      createdAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
    );
    _feedbackByOrder[target.code] = [
      ...(_feedbackByOrder[target.code] ?? const []),
      item,
    ];
    _orders[orderIdx] = _copyOrder(
      target,
      hasFeedback: true,
      feedbackRating: rating,
      feedbackComment: cleanComment,
    );
    final wfIdx = _workflowOrders.indexWhere(
      (w) => w.code.toUpperCase() == normalizedCode,
    );
    if (wfIdx >= 0) {
      _workflowOrders[wfIdx] = _copyWorkflow(
        _workflowOrders[wfIdx],
        order: _copyOrder(
          _workflowOrders[wfIdx].order,
          hasFeedback: true,
          feedbackRating: rating,
          feedbackComment: cleanComment,
        ),
      );
    }
    return item;
  }

  @override
  Future<List<BillingAccountModel>> listRetailBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) =>
      listBillingAccounts(query: query, status: status, cityCode: cityCode);

  @override
  Future<BillingAccountModel> recordRetailPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    String? method,
    String? reference,
    String? note,
    String? operationId,
  }) =>
      _applyPayment(
        accountId,
        amount: amount,
        invoiceId: invoiceId,
        channel: 'RetailOutlet',
        actor: _session.username ?? 'retail.demo',
        note: note ?? 'Counter settlement',
        method: method ?? 'Cash',
        reference: reference,
      );

  // --- Billing & Deposits ---

  @override
  Future<List<BillingAccountModel>> listBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) async {
    return _billing.where((b) {
      final q = query?.trim().toLowerCase() ?? '';
      final matchesQ = q.isEmpty ||
          b.accountId.toLowerCase().contains(q) ||
          b.customerName.toLowerCase().contains(q) ||
          b.orderCode.toLowerCase().contains(q);
      final matchesStatus = status == null ||
          status.isEmpty ||
          status.toUpperCase() == 'ALL' ||
          b.invoiceStatus.toLowerCase() == status.toLowerCase();
      final matchesCity = cityCode == null ||
          cityCode.isEmpty ||
          cityCode.toUpperCase() == 'ALL' ||
          b.cityCode == cityCode;
      return matchesQ && matchesStatus && matchesCity;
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
    final idx = _billing.indexWhere((b) => b.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Billing account not found.');
    if (periodStart != null &&
        periodStart.trim().isNotEmpty &&
        periodEnd != null &&
        periodEnd.trim().isNotEmpty) {
      final ps = DateTime.tryParse(periodStart.trim());
      final pe = DateTime.tryParse(periodEnd.trim());
      if (ps != null && pe != null && !pe.isAfter(ps)) {
        throw const NexusApiException(
          400,
          'Billing period end must be after billing period start.',
        );
      }
    }
    final b = _billing[idx];
    if (b.connectionStatus == 'PermanentlyInactive') {
      throw const NexusApiException(
        409,
        'Cannot generate new invoices for a permanently terminated connection.',
      );
    }
    final usage = roundUsd(
      (localMinutes * 0.02) +
          (stdMinutes * 0.05) +
          ((mobileMinutes ?? 0) * 0.04),
    );
    final rental = roundUsd(b.currentTotal > 0 ? 225.0 * b.connectionCount : 100.0);
    final cleanEquip = roundUsd(equipmentFee);
    final subtotal = roundUsd(rental + usage + cleanEquip);
    final tax = computeNexusServiceTax(subtotal);
    final total = roundUsd(subtotal + tax + b.currentDue);
    final periodLabel = (periodStart != null &&
            periodStart.trim().isNotEmpty &&
            periodEnd != null &&
            periodEnd.trim().isNotEmpty)
        ? '${periodStart.trim().split('T').first} → ${periodEnd.trim().split('T').first}'
        : 'Current Cycle';
    final endIso = (periodEnd != null && periodEnd.trim().isNotEmpty)
        ? periodEnd.trim()
        : DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String();
    final inv = InvoiceModel(
      id: DateTime.now().millisecondsSinceEpoch,
      invoiceNumber: 'INV-${DateTime.now().millisecondsSinceEpoch % 100000}',
      periodLabel: periodLabel,
      rentalAmount: rental,
      callUsageAmount: usage,
      equipmentFee: cleanEquip,
      taxAmount: tax,
      previousDueBalance: b.currentDue,
      totalAmount: total,
      paidAmount: 0,
      dueAmount: total,
      status: 'Unpaid',
      billingPeriodEndIso: endIso,
      localMinutes: localMinutes.round(),
      stdMinutes: stdMinutes.round(),
      mobileMinutes: (mobileMinutes ?? 0).round(),
    );
    final updated = BillingAccountModel(
      accountId: b.accountId,
      orderCode: b.orderCode,
      customerName: b.customerName,
      customerCode: b.customerCode,
      planName: b.planName,
      type: b.type,
      cityCode: b.cityCode,
      connectionCount: b.connectionCount,
      connectionStatus: b.connectionStatus,
      invoiceStatus: 'Unpaid',
      currentTotal: total,
      currentPaid: 0,
      currentDue: total,
      depositHeld: b.depositHeld,
      refundStatus: b.refundStatus,
      refundAmount: b.refundAmount,
      refundedAt: b.refundedAt,
      localMinutes: localMinutes.round(),
      stdMinutes: stdMinutes.round(),
      mobileMinutes: (mobileMinutes ?? 0).round(),
      invoices: [inv, ...b.invoices],
      payments: b.payments,
      latestInvoiceId: inv.id,
      latestInvoiceNumber: inv.invoiceNumber,
    );
    _billing[idx] = updated;
    return updated;
  }

  @override
  Future<BillingAccountModel> recordBillingPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    String? method,
    String? reference,
    String? note,
    String? operationId,
  }) =>
      _applyPayment(
        accountId,
        amount: amount,
        invoiceId: invoiceId,
        channel: 'CityOffice',
        actor: _session.username ?? 'billing.demo',
        note: note ?? 'City office collection',
        method: method ?? 'Cash',
        reference: reference,
      );

  @override
  Future<BillingAccountModel> reversePayment(
    int paymentId, {
    required String reason,
  }) async {
    if (_session.isAuthenticated &&
        _session.nexusRole != NexusRole.billing &&
        _session.nexusRole != NexusRole.admin) {
      throw const NexusApiException(
        403,
        'Only Billing or Admin staff can reverse a payment.',
      );
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw const NexusApiException(
        400,
        'Enter a reason for reversing this payment.',
      );
    }
    var accountIdx = -1;
    var paymentIdx = -1;
    for (var i = 0; i < _billing.length; i++) {
      final pIdx = _billing[i].payments.indexWhere((p) => p.id == paymentId);
      if (pIdx >= 0) {
        accountIdx = i;
        paymentIdx = pIdx;
        break;
      }
    }
    if (accountIdx < 0 || paymentIdx < 0) {
      throw const NexusApiException(404, 'Payment transaction not found.');
    }
    final b = _billing[accountIdx];
    final payment = b.payments[paymentIdx];
    if (payment.isReversed) {
      throw const NexusApiException(
        409,
        'This payment has already been reversed.',
      );
    }
    final invIdx = b.invoices.indexWhere(
      (i) => i.invoiceNumber == payment.invoiceNumber,
    );
    if (invIdx < 0) {
      throw const NexusApiException(404, 'Associated invoice not found.');
    }
    final inv = b.invoices[invIdx];
    if (inv.status == 'RolledOver') {
      throw const NexusApiException(
        409,
        'Cannot reverse a payment on a rolled-over invoice.',
      );
    }
    if (b.latestInvoiceId == null || inv.id != b.latestInvoiceId) {
      throw const NexusApiException(
        409,
        'Only payments on the latest active invoice can be reversed.',
      );
    }
    final nextPaid = max(0.0, roundUsd(inv.paidAmount - payment.amount));
    final nextDue = max(0.0, roundUsd(inv.totalAmount - nextPaid));
    final nextStatus = nextDue <= 0.0 ? 'Paid' : 'Unpaid';
    final updatedPayments = List<PaymentRecordModel>.of(b.payments);
    updatedPayments[paymentIdx] = PaymentRecordModel(
      id: payment.id,
      receiptCode: payment.receiptCode,
      invoiceNumber: payment.invoiceNumber,
      amount: payment.amount,
      paidAt: payment.paidAt,
      channel: payment.channel,
      actor: payment.actor,
      note: payment.note,
      method: payment.method,
      reference: payment.reference,
      isReversed: true,
      reversalReason: cleanReason,
    );
    final updatedInvoices = List<InvoiceModel>.of(b.invoices);
    updatedInvoices[invIdx] = InvoiceModel(
      id: inv.id,
      invoiceNumber: inv.invoiceNumber,
      periodLabel: inv.periodLabel,
      rentalAmount: inv.rentalAmount,
      callUsageAmount: inv.callUsageAmount,
      equipmentFee: inv.equipmentFee,
      taxAmount: inv.taxAmount,
      previousDueBalance: inv.previousDueBalance,
      totalAmount: inv.totalAmount,
      paidAmount: nextPaid,
      dueAmount: nextDue,
      status: nextStatus,
      billingPeriodEndIso: inv.billingPeriodEndIso,
      paidAt: nextDue > 0.0 ? null : inv.paidAt,
      dueDate: inv.dueDate,
      discountAmount: inv.discountAmount,
      discountPercent: inv.discountPercent,
      localMinutes: inv.localMinutes,
      stdMinutes: inv.stdMinutes,
      mobileMinutes: inv.mobileMinutes,
    );
    final updated = BillingAccountModel(
      accountId: b.accountId,
      orderCode: b.orderCode,
      customerName: b.customerName,
      customerCode: b.customerCode,
      planName: b.planName,
      type: b.type,
      cityCode: b.cityCode,
      connectionCount: b.connectionCount,
      connectionStatus: b.connectionStatus,
      invoiceStatus: nextStatus,
      currentTotal: b.currentTotal,
      currentPaid: nextPaid,
      currentDue: nextDue,
      depositHeld: b.depositHeld,
      refundStatus: b.refundStatus,
      refundAmount: b.refundAmount,
      refundedAt: b.refundedAt,
      localMinutes: b.localMinutes,
      stdMinutes: b.stdMinutes,
      mobileMinutes: b.mobileMinutes,
      discountAmount: b.discountAmount,
      discountPercent: b.discountPercent,
      invoices: updatedInvoices,
      payments: updatedPayments,
      latestInvoiceId: b.latestInvoiceId,
      latestInvoiceNumber: b.latestInvoiceNumber,
      dueDate: b.dueDate,
      paidAt: nextDue > 0.0 ? null : b.paidAt,
    );
    _billing[accountIdx] = updated;
    return updated;
  }

  @override
  Future<List<DepositLedgerModel>> listDeposits({String? query}) async {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return List.of(_deposits);
    return _deposits
        .where((d) =>
            d.orderCode.toLowerCase().contains(q) ||
            d.customerName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Future<DepositLedgerModel> collectDeposit(
    String orderCode, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  }) async {
    if (_session.nexusRole != NexusRole.billing) {
      throw const NexusApiException(
        403,
        'Only Billing staff can record legacy deposit collections.',
      );
    }
    final idx = _deposits.indexWhere((d) => d.orderCode == orderCode);
    if (idx < 0) throw const NexusApiException(404, 'Deposit record not found.');
    final d = _deposits[idx];
    if (d.orderStatus != 'Feasible') {
      throw const NexusApiException(
        409,
        'Collect a deposit after feasibility and before activation.',
      );
    }
    if (amount <= 0 || amount > d.remainingToCollect) {
      throw const NexusApiException(
        409,
        'Collection exceeds the remaining required deposit.',
      );
    }
    final nextCollected = roundUsd(d.collectedAmount + amount);
    final nextStatus =
        nextCollected >= d.requiredAmount ? 'Collected' : 'PartiallyCollected';
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final tx = DepositTransactionModel(
      id: ++_nextId,
      operationId: operationId,
      kind: 'Collection',
      amount: roundUsd(amount),
      reference: reference.trim(),
      method: method.trim(),
      actor: _session.username ?? 'billing.demo',
      at: nowLabel,
      note: note.trim(),
      collectedAfter: nextCollected,
      refundedAfter: d.refundedAmount,
    );
    final updated = DepositLedgerModel(
      orderCode: d.orderCode,
      accountId: d.accountId,
      customerName: d.customerName,
      type: d.type,
      connectionCount: d.connectionCount,
      orderStatus: d.orderStatus,
      grossDeposit: d.grossDeposit,
      bulkDiscountPercent: d.bulkDiscountPercent,
      requiredAmount: d.requiredAmount,
      collectedAmount: nextCollected,
      refundedAmount: d.refundedAmount,
      status: nextStatus,
      lastUpdated: nowLabel,
      connectionStatus: d.connectionStatus,
      transactions: [...d.transactions, tx],
    );
    _deposits[idx] = updated;
    return updated;
  }

  @override
  Future<DepositLedgerModel> refundDeposit(
    String orderCode, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  }) async {
    final idx = _deposits.indexWhere((d) => d.orderCode == orderCode);
    if (idx < 0) throw const NexusApiException(404, 'Deposit record not found.');
    final d = _deposits[idx];
    final isClosed = d.orderStatus == 'Cancelled' ||
        d.orderStatus == 'NotFeasible' ||
        d.connectionStatus == 'PermanentlyInactive';
    if (!isClosed) {
      throw const NexusApiException(
        409,
        'Refund only after cancellation, non-feasibility or permanent termination.',
      );
    }
    if (amount <= 0 || amount > d.refundableAmount) {
      throw const NexusApiException(
        409,
        'Refund exceeds the verified deposit balance.',
      );
    }
    final nextRefunded = roundUsd(d.refundedAmount + amount);
    final nextStatus =
        roundUsd(d.collectedAmount - nextRefunded) <= 0 ? 'Refunded' : 'RefundPending';
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final tx = DepositTransactionModel(
      id: ++_nextId,
      operationId: operationId,
      kind: 'Refund',
      amount: roundUsd(amount),
      reference: reference.trim(),
      method: method.trim(),
      actor: _session.username ?? 'billing.demo',
      at: nowLabel,
      note: note.trim(),
      collectedAfter: d.collectedAmount,
      refundedAfter: nextRefunded,
    );
    final updated = DepositLedgerModel(
      orderCode: d.orderCode,
      accountId: d.accountId,
      customerName: d.customerName,
      type: d.type,
      connectionCount: d.connectionCount,
      orderStatus: d.orderStatus,
      grossDeposit: d.grossDeposit,
      bulkDiscountPercent: d.bulkDiscountPercent,
      requiredAmount: d.requiredAmount,
      collectedAmount: d.collectedAmount,
      refundedAmount: nextRefunded,
      status: nextStatus,
      lastUpdated: nowLabel,
      connectionStatus: d.connectionStatus,
      transactions: [...d.transactions, tx],
    );
    _deposits[idx] = updated;
    return updated;
  }

  // --- Admin & Plan Changes ---

  @override
  Future<List<StaffAccountModel>> listEmployees() async => List.of(_employees);

  @override
  Future<List<PlanChangeRequestModel>> listPlanChanges({String? status}) async {
    if (status == null || status.trim().isEmpty) return List.of(_planChanges);
    return _planChanges
        .where((p) => p.status.toLowerCase() == status.trim().toLowerCase())
        .toList();
  }

  @override
  Future<PlanChangeRequestModel> approvePlanChange(
    int requestId, {
    String? reviewNote,
  }) async {
    if (_session.isAuthenticated &&
        _session.nexusRole != NexusRole.admin &&
        _session.nexusRole != NexusRole.techLead) {
      throw const NexusApiException(
        403,
        'Only Admin or Tech-Lead can approve plan changes.',
      );
    }
    final idx = _planChanges.indexWhere((p) => p.id == requestId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Plan change request not found.');
    }
    final existing = _planChanges[idx];
    if (existing.status != 'Pending') {
      throw const NexusApiException(409, 'Request has already been reviewed.');
    }
    final connIdx = _connections.indexWhere(
      (c) =>
          (existing.connectionId != null && c.id == existing.connectionId) ||
          c.accountId == existing.accountId,
    );
    if (connIdx < 0) {
      throw const NexusApiException(404, 'Associated order not found.');
    }
    final conn = _connections[connIdx];
    if (conn.status != 'Active') {
      throw const NexusApiException(
        409,
        'Only active connections can approve plan changes.',
      );
    }
    final targetPlan = _plans
        .where(
          (p) =>
              (existing.targetPlanId != null && p.id == existing.targetPlanId) ||
              p.name == existing.targetPlanName,
        )
        .firstOrNull;
    if (targetPlan != null && !targetPlan.active) {
      throw const NexusApiException(
        409,
        'Target plan is archived or inactive.',
      );
    }
    if (targetPlan != null && targetPlan.type != conn.type) {
      throw const NexusApiException(
        400,
        "Target plan must match the connection's service type.",
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final reviewer = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    final approved = PlanChangeRequestModel(
      id: existing.id,
      accountId: existing.accountId,
      customerName: existing.customerName,
      currentPlanName: existing.currentPlanName,
      targetPlanName: targetPlan?.name ?? existing.targetPlanName,
      type: existing.type,
      requestedBy: existing.requestedBy,
      requestedAt: existing.requestedAt,
      status: 'Approved',
      note: existing.note,
      connectionId: existing.connectionId ?? conn.id,
      currentPlanId: existing.currentPlanId,
      currentPlanPrice: existing.currentPlanPrice,
      targetPlanId: targetPlan?.id ?? existing.targetPlanId,
      targetPlanPrice: targetPlan?.price ?? existing.targetPlanPrice,
      requestedById: existing.requestedById,
      reviewedById: reviewer?.id,
      reviewedByName:
          reviewer?.displayName ?? _session.displayName ?? _session.username,
      reviewedAt: nowLabel,
    );
    _planChanges[idx] = approved;
    final nextPlanName = targetPlan?.name ?? existing.targetPlanName;
    _connections[connIdx] = ConnectionModel(
      id: conn.id,
      accountId: conn.accountId,
      orderCode: conn.orderCode,
      customerName: conn.customerName,
      customerPhone: conn.customerPhone,
      cityCode: conn.cityCode,
      planName: nextPlanName,
      type: conn.type,
      status: conn.status,
      activatedAt: conn.activatedAt,
      equipmentName: conn.equipmentName,
      connectionCount: conn.connectionCount,
      depositHeld: conn.depositHeld,
      refundStatus: conn.refundStatus,
      suspendReason: conn.suspendReason,
      suspendedAt: conn.suspendedAt,
      terminatedAt: conn.terminatedAt,
      isOverdue: conn.isOverdue,
      overdueAmount: conn.overdueAmount,
    );
    return approved;
  }

  @override
  Future<PlanChangeRequestModel> rejectPlanChange(
    int requestId, {
    String? reviewNote,
  }) async {
    if (_session.isAuthenticated &&
        _session.nexusRole != NexusRole.admin &&
        _session.nexusRole != NexusRole.techLead) {
      throw const NexusApiException(
        403,
        'Only Admin or Tech-Lead can reject plan changes.',
      );
    }
    final idx = _planChanges.indexWhere((p) => p.id == requestId);
    if (idx < 0) {
      throw const NexusApiException(404, 'Plan change request not found.');
    }
    final existing = _planChanges[idx];
    if (existing.status != 'Pending') {
      throw const NexusApiException(409, 'Request has already been reviewed.');
    }
    final trimmedNote = reviewNote?.trim();
    if (trimmedNote != null && trimmedNote.length > 500) {
      throw const NexusApiException(
        400,
        'Review note must not exceed 500 characters.',
      );
    }
    final nowLabel = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final reviewer = _employees
        .where(
          (e) =>
              e.username.toLowerCase() ==
              (_session.username ?? '').trim().toLowerCase(),
        )
        .firstOrNull;
    final rejected = PlanChangeRequestModel(
      id: existing.id,
      accountId: existing.accountId,
      customerName: existing.customerName,
      currentPlanName: existing.currentPlanName,
      targetPlanName: existing.targetPlanName,
      type: existing.type,
      requestedBy: existing.requestedBy,
      requestedAt: existing.requestedAt,
      status: 'Rejected',
      note: (trimmedNote != null && trimmedNote.isNotEmpty)
          ? trimmedNote
          : existing.note,
      connectionId: existing.connectionId,
      currentPlanId: existing.currentPlanId,
      currentPlanPrice: existing.currentPlanPrice,
      targetPlanId: existing.targetPlanId,
      targetPlanPrice: existing.targetPlanPrice,
      requestedById: existing.requestedById,
      reviewedById: reviewer?.id,
      reviewedByName:
          reviewer?.displayName ?? _session.displayName ?? _session.username,
      reviewedAt: nowLabel,
    );
    _planChanges[idx] = rejected;
    return rejected;
  }

  // --- Helpers ---

  bool _matchesQuery(OrderWorkflowModel w, String? query) {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return true;
    return w.code.toLowerCase().contains(q) ||
        w.customerName.toLowerCase().contains(q) ||
        w.customerPhone.toLowerCase().contains(q);
  }

  int _findWorkflowIndex(String code) {
    final idx = _workflowOrders.indexWhere((o) => o.code == code);
    if (idx < 0) throw const NexusApiException(404, 'Workflow order not found.');
    return idx;
  }

  OrderWorkflowModel _findWorkflow(String code) =>
      _workflowOrders[_findWorkflowIndex(code)];

  void _saveWorkflow(int idx, OrderWorkflowModel updated) {
    final hasPendingStage2 = updated.pendingStage2Payment != null;
    final syncedOrder = updated.order.hasPendingStage2Payment == hasPendingStage2
        ? updated.order
        : updated.order.copyWith(hasPendingStage2Payment: hasPendingStage2);
    final syncedWorkflow = identical(syncedOrder, updated.order)
        ? updated
        : _copyWorkflow(updated, order: syncedOrder);
    _workflowOrders[idx] = syncedWorkflow;
    final orderIdx = _orders.indexWhere((o) => o.code == syncedWorkflow.code);
    if (orderIdx >= 0) {
      _orders[orderIdx] = syncedWorkflow.order;
    }
    _syncDepositFromWorkflow(syncedWorkflow);
  }

  void _syncDepositFromWorkflow(
    OrderWorkflowModel w, {
    String? accountId,
    String? connectionStatus,
  }) {
    final idx = _deposits.indexWhere((d) => d.orderCode == w.code);
    final gross = roundUsd(w.serviceType.standardDeposit * w.connectionCount);
    final existing = idx >= 0 ? _deposits[idx] : null;
    final nextConnStatus = connectionStatus ??
        existing?.connectionStatus ??
        (w.status == 'Connected' ? 'Active' : null);
    final isClosed = w.status == 'Cancelled' ||
        w.status == 'NotFeasible' ||
        nextConnStatus == 'PermanentlyInactive';
    final balanceHeld = roundUsd(w.depositCollected - w.depositRefunded);
    final nextStatus = isClosed
        ? (balanceHeld > 0
            ? 'RefundPending'
            : (w.depositRefunded > 0 ? 'Refunded' : 'Closed'))
        : w.depositStatus;
    final entry = DepositLedgerModel(
      orderCode: w.code,
      accountId: accountId ?? w.accountId ?? existing?.accountId,
      customerName: w.customerName,
      type: w.serviceType,
      connectionCount: w.connectionCount,
      orderStatus: w.status,
      grossDeposit: existing?.grossDeposit ?? gross,
      bulkDiscountPercent: w.order.bulkDiscountPercent,
      requiredAmount: w.depositRequired,
      collectedAmount: w.depositCollected,
      refundedAmount: w.depositRefunded,
      status: nextStatus,
      lastUpdated: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      connectionStatus: nextConnStatus,
      transactions: existing?.transactions ?? const [],
    );
    if (idx >= 0) {
      _deposits[idx] = entry;
    } else {
      _deposits.insert(0, entry);
    }
  }

  void _syncDepositConnectionStatus(ConnectionModel c) {
    final idx = _deposits.indexWhere(
      (d) => d.orderCode == c.orderCode || d.accountId == c.accountId,
    );
    if (idx >= 0) {
      final d = _deposits[idx];
      final closed = c.status == 'PermanentlyInactive';
      final nextStatus = closed
          ? (d.balanceHeld > 0
              ? 'RefundPending'
              : (d.refundedAmount > 0 ? 'Refunded' : 'Closed'))
          : d.status;
      _deposits[idx] = DepositLedgerModel(
        orderCode: d.orderCode,
        accountId: d.accountId ?? c.accountId,
        customerName: d.customerName,
        type: d.type,
        connectionCount: d.connectionCount,
        orderStatus: d.orderStatus,
        grossDeposit: d.grossDeposit,
        bulkDiscountPercent: d.bulkDiscountPercent,
        requiredAmount: d.requiredAmount,
        collectedAmount: d.collectedAmount,
        refundedAmount: d.refundedAmount,
        status: nextStatus,
        lastUpdated: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
        connectionStatus: c.status,
        transactions: d.transactions,
      );
    }
  }

  void _syncOwnedCustomerDetails({
    required int customerId,
    required String customerCode,
    required String previousName,
    required String newName,
    required String newPhone,
    required String newAddress,
    required String newCityCode,
    required String email,
    String? contactPerson,
    String? taxId,
    required String customerType,
  }) {
    final custIdx = _customers.indexWhere(
      (c) => c.id == customerId || c.code == customerCode,
    );
    if (custIdx >= 0) {
      final prev = _customers[custIdx];
      _customers[custIdx] = CustomerModel(
        id: prev.id,
        code: prev.code,
        name: newName,
        phone: newPhone,
        address: newAddress,
        cityCode: newCityCode,
        email: email,
        customerType: customerType,
        status: prev.status,
        taxId: taxId,
        contactPerson: contactPerson,
        portalUsername: prev.portalUsername,
        portalPasswordChangedByUser: prev.portalPasswordChangedByUser,
      );
    }

    for (var i = 0; i < _requests.length; i++) {
      final r = _requests[i];
      if (r.customerId == customerId) {
        _requests[i] = ServiceRequestModel(
          id: r.id,
          customerId: r.customerId,
          customerName: newName,
          customerPhone: newPhone,
          planId: r.planId,
          planName: r.planName,
          type: r.type,
          cityCode: r.cityCode,
          address: r.address,
          hasNexusLandline: r.hasNexusLandline,
          price: r.price,
          connectionCount: r.connectionCount,
          createdAt: r.createdAt,
          requestedProductId: r.requestedProductId,
          requestedProductName: r.requestedProductName,
        );
      }
    }

    final ownedOrderCodes = <String>{};
    final ownedAccountIds = <String>{};

    for (var i = 0; i < _orders.length; i++) {
      final o = _orders[i];
      if (o.customerCode == customerCode) {
        ownedOrderCodes.add(o.code);
        if (o.accountId != null) ownedAccountIds.add(o.accountId!);
        _orders[i] = _copyOrder(
          o,
          customerName: newName,
          customerPhone: newPhone,
        );
      }
    }

    for (var i = 0; i < _workflowOrders.length; i++) {
      final w = _workflowOrders[i];
      if (w.order.customerCode == customerCode) {
        ownedOrderCodes.add(w.code);
        if (w.accountId != null) ownedAccountIds.add(w.accountId!);
        _workflowOrders[i] = _copyWorkflow(
          w,
          order: _copyOrder(
            w.order,
            customerName: newName,
            customerPhone: newPhone,
          ),
        );
      }
    }

    for (var i = 0; i < _billing.length; i++) {
      final b = _billing[i];
      if (b.customerCode == customerCode) {
        ownedAccountIds.add(b.accountId);
        ownedOrderCodes.add(b.orderCode);
        _billing[i] = BillingAccountModel(
          accountId: b.accountId,
          orderCode: b.orderCode,
          customerName: newName,
          customerCode: b.customerCode,
          planName: b.planName,
          type: b.type,
          cityCode: b.cityCode,
          connectionCount: b.connectionCount,
          connectionStatus: b.connectionStatus,
          invoiceStatus: b.invoiceStatus,
          currentTotal: b.currentTotal,
          currentPaid: b.currentPaid,
          currentDue: b.currentDue,
          depositHeld: b.depositHeld,
          refundStatus: b.refundStatus,
          refundAmount: b.refundAmount,
          refundedAt: b.refundedAt,
          localMinutes: b.localMinutes,
          stdMinutes: b.stdMinutes,
          mobileMinutes: b.mobileMinutes,
          discountAmount: b.discountAmount,
          discountPercent: b.discountPercent,
          invoices: b.invoices,
          payments: b.payments,
          latestInvoiceId: b.latestInvoiceId,
          latestInvoiceNumber: b.latestInvoiceNumber,
          dueDate: b.dueDate,
          paidAt: b.paidAt,
        );
      }
    }

    for (var i = 0; i < _connections.length; i++) {
      final c = _connections[i];
      if (ownedAccountIds.contains(c.accountId) ||
          ownedOrderCodes.contains(c.orderCode) ||
          c.customerName == previousName) {
        ownedAccountIds.add(c.accountId);
        ownedOrderCodes.add(c.orderCode);
        _connections[i] = ConnectionModel(
          id: c.id,
          accountId: c.accountId,
          orderCode: c.orderCode,
          customerName: newName,
          customerPhone: newPhone,
          cityCode: c.cityCode,
          planName: c.planName,
          type: c.type,
          status: c.status,
          activatedAt: c.activatedAt,
          equipmentName: c.equipmentName,
          connectionCount: c.connectionCount,
          depositHeld: c.depositHeld,
          refundStatus: c.refundStatus,
          suspendReason: c.suspendReason,
          suspendedAt: c.suspendedAt,
          terminatedAt: c.terminatedAt,
          isOverdue: c.isOverdue,
          overdueAmount: c.overdueAmount,
        );
      }
    }

    for (var i = 0; i < _deposits.length; i++) {
      final d = _deposits[i];
      if (ownedOrderCodes.contains(d.orderCode) ||
          (d.accountId != null && ownedAccountIds.contains(d.accountId)) ||
          d.customerName == previousName) {
        _deposits[i] = DepositLedgerModel(
          orderCode: d.orderCode,
          accountId: d.accountId,
          customerName: newName,
          type: d.type,
          connectionCount: d.connectionCount,
          orderStatus: d.orderStatus,
          grossDeposit: d.grossDeposit,
          bulkDiscountPercent: d.bulkDiscountPercent,
          requiredAmount: d.requiredAmount,
          collectedAmount: d.collectedAmount,
          refundedAmount: d.refundedAmount,
          status: d.status,
          lastUpdated: d.lastUpdated,
          remainingToCollectOverride: d.remainingToCollectOverride,
          refundableAmountOverride: d.refundableAmountOverride,
          connectionStatus: d.connectionStatus,
          transactions: d.transactions,
        );
      }
    }

    for (var i = 0; i < _planChanges.length; i++) {
      final p = _planChanges[i];
      if (ownedAccountIds.contains(p.accountId) ||
          p.customerName == previousName) {
        _planChanges[i] = PlanChangeRequestModel(
          id: p.id,
          accountId: p.accountId,
          customerName: newName,
          currentPlanName: p.currentPlanName,
          targetPlanName: p.targetPlanName,
          type: p.type,
          requestedBy: p.requestedBy,
          requestedAt: p.requestedAt,
          status: p.status,
          note: p.note,
          connectionId: p.connectionId,
          currentPlanId: p.currentPlanId,
          currentPlanPrice: p.currentPlanPrice,
          targetPlanId: p.targetPlanId,
          targetPlanPrice: p.targetPlanPrice,
          requestedById: p.requestedById,
          reviewedById: p.reviewedById,
          reviewedByName: p.reviewedByName,
          reviewedAt: p.reviewedAt,
        );
      }
    }
  }

  OrderModel _copyOrder(
    OrderModel prev, {
    String? status,
    String? customerName,
    String? customerPhone,
    String? depositStatus,
    double? depositCollected,
    String? accountId,
    String? activatedAt,
    int? assignedProductId,
    String? assignedProductName,
    int? feedbackRating,
    String? feedbackComment,
    double? additionalChargeTotal,
    double? additionalChargePaid,
    bool? hasPendingStage2Payment,
    bool? hasFeedback,
    OrderTimelineEntry? extraEvent,
  }) {
    return OrderModel(
      code: prev.code,
      requestId: prev.requestId,
      status: status ?? prev.status,
      customerName: customerName ?? prev.customerName,
      customerCode: prev.customerCode,
      customerPhone: customerPhone ?? prev.customerPhone,
      cityCode: prev.cityCode,
      address: prev.address,
      planName: prev.planName,
      type: prev.type,
      connectionCount: prev.connectionCount,
      snapshotPrice: prev.snapshotPrice,
      hasNexusLandline: prev.hasNexusLandline,
      createdAt: prev.createdAt,
      depositStatus: depositStatus ?? prev.depositStatus,
      depositCollected: depositCollected ?? prev.depositCollected,
      depositRequired: prev.depositRequired,
      bulkDiscountPercent: prev.bulkDiscountPercent,
      timeline: extraEvent == null
          ? prev.timeline
          : [...prev.timeline, extraEvent],
      accountId: accountId ?? prev.accountId,
      activatedAt: activatedAt ?? prev.activatedAt,
      assignedProductId: assignedProductId ?? prev.assignedProductId,
      assignedProductName: assignedProductName ?? prev.assignedProductName,
      feedbackRating: feedbackRating ?? prev.feedbackRating,
      feedbackComment: feedbackComment ?? prev.feedbackComment,
      additionalChargeTotal:
          additionalChargeTotal ?? prev.additionalChargeTotal,
      additionalChargePaid: additionalChargePaid ?? prev.additionalChargePaid,
      hasPendingStage2Payment:
          hasPendingStage2Payment ?? prev.hasPendingStage2Payment,
      hasFeedback: hasFeedback ?? prev.hasFeedback,
      requestedProductId: prev.requestedProductId,
      requestedProductName: prev.requestedProductName,
    );
  }

  OrderWorkflowModel _copyWorkflow(
    OrderWorkflowModel prev, {
    OrderModel? order,
    double? depositCollected,
    double? depositRefunded,
    String? depositStatus,
    double? additionalChargeSubtotal,
    double? additionalChargeTax,
    double? additionalChargeTotal,
    double? additionalChargePaid,
    double? additionalChargeRefunded,
    double? additionalChargeRemaining,
    List<OrderStagePaymentModel>? stagePayments,
    List<SurveyReportModel>? surveyReports,
    List<InstallationReportModel>? installationReports,
  }) {
    return OrderWorkflowModel(
      order: order ?? prev.order,
      depositRequired: prev.depositRequired,
      depositCollected: depositCollected ?? prev.depositCollected,
      depositRefunded: depositRefunded ?? prev.depositRefunded,
      depositStatus: depositStatus ?? prev.depositStatus,
      additionalChargeSubtotal:
          additionalChargeSubtotal ?? prev.additionalChargeSubtotal,
      additionalChargeTax: additionalChargeTax ?? prev.additionalChargeTax,
      additionalChargeTotal:
          additionalChargeTotal ?? prev.additionalChargeTotal,
      additionalChargePaid: additionalChargePaid ?? prev.additionalChargePaid,
      additionalChargeRefunded:
          additionalChargeRefunded ?? prev.additionalChargeRefunded,
      additionalChargeRemaining:
          additionalChargeRemaining ?? prev.additionalChargeRemaining,
      requestedProductId: prev.requestedProductId,
      requestedProductName: prev.requestedProductName,
      stagePayments: stagePayments ?? prev.stagePayments,
      surveyReports: surveyReports ?? prev.surveyReports,
      installationReports: installationReports ?? prev.installationReports,
    );
  }

  Future<BillingAccountModel> _applyPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    required String channel,
    required String actor,
    required String note,
    String method = 'Cash',
    String? reference,
  }) async {
    final idx = _billing.indexWhere((b) => b.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Billing account not found.');
    final b = _billing[idx];
    if (b.invoiceStatus == 'NotBilled' || b.latestInvoiceId == null) {
      throw const NexusApiException(
        409,
        'Create a billing record before recording payment.',
      );
    }
    if (invoiceId != null && b.latestInvoiceId != invoiceId) {
      throw const NexusApiException(
        409,
        'Only the current active invoice can be paid.',
      );
    }
    if (b.invoiceStatus == 'Paid' || b.currentDue <= 0) {
      throw const NexusApiException(
        409,
        'This invoice is already paid. Check payment history before recording another receipt.',
      );
    }
    final targetDue = roundUsd(b.currentDue);
    if (amount != null) {
      final rounded = roundUsd(amount);
      if (rounded <= 0) {
        throw const NexusApiException(
          400,
          'Payment amount must be greater than zero.',
        );
      }
      if (rounded < targetDue) {
        throw const NexusApiException(
          400,
          'Invoices must be paid in full. Partial payments are not supported.',
        );
      }
      if (rounded > targetDue) {
        throw const NexusApiException(
          409,
          "Payment must match the invoice's full remaining balance. Refresh the invoice before recording the receipt.",
        );
      }
    }
    final payAmount = targetDue;
    final nextPaid = roundUsd(b.currentPaid + payAmount);
    const nextDue = 0.0;
    const nextStatus = 'Paid';
    final paymentId = ++_nextId;
    final nowPaidAt = formatUtcLabel(DateTime.now().toUtc().toIso8601String());
    final payment = PaymentRecordModel(
      id: paymentId,
      receiptCode: 'PAY-${paymentId.toString().padLeft(10, '0')}',
      invoiceNumber: b.latestInvoiceNumber ??
          (b.invoices.isNotEmpty ? b.invoices.first.invoiceNumber : 'INV-CURRENT'),
      amount: payAmount,
      paidAt: nowPaidAt,
      channel: channel,
      actor: actor,
      note: note,
      method: method,
      reference: reference,
    );
    final updatedInvoices = b.invoices.map((inv) {
      if (inv.id != b.latestInvoiceId) return inv;
      return InvoiceModel(
        id: inv.id,
        invoiceNumber: inv.invoiceNumber,
        periodLabel: inv.periodLabel,
        rentalAmount: inv.rentalAmount,
        callUsageAmount: inv.callUsageAmount,
        equipmentFee: inv.equipmentFee,
        taxAmount: inv.taxAmount,
        previousDueBalance: inv.previousDueBalance,
        totalAmount: inv.totalAmount,
        paidAmount: inv.totalAmount,
        dueAmount: 0.0,
        status: 'Paid',
        billingPeriodEndIso: inv.billingPeriodEndIso,
        paidAt: nowPaidAt,
        dueDate: inv.dueDate,
        discountAmount: inv.discountAmount,
        discountPercent: inv.discountPercent,
        localMinutes: inv.localMinutes,
        stdMinutes: inv.stdMinutes,
        mobileMinutes: inv.mobileMinutes,
      );
    }).toList();
    final updated = BillingAccountModel(
      accountId: b.accountId,
      orderCode: b.orderCode,
      customerName: b.customerName,
      customerCode: b.customerCode,
      planName: b.planName,
      type: b.type,
      cityCode: b.cityCode,
      connectionCount: b.connectionCount,
      connectionStatus: b.connectionStatus,
      invoiceStatus: nextStatus,
      currentTotal: b.currentTotal,
      currentPaid: nextPaid,
      currentDue: nextDue,
      depositHeld: b.depositHeld,
      refundStatus: b.refundStatus,
      refundAmount: b.refundAmount,
      refundedAt: b.refundedAt,
      localMinutes: b.localMinutes,
      stdMinutes: b.stdMinutes,
      mobileMinutes: b.mobileMinutes,
      discountAmount: b.discountAmount,
      discountPercent: b.discountPercent,
      invoices: updatedInvoices,
      payments: [payment, ...b.payments],
      latestInvoiceId: b.latestInvoiceId,
      latestInvoiceNumber: b.latestInvoiceNumber,
      dueDate: b.dueDate,
      paidAt: nowPaidAt,
    );
    _billing[idx] = updated;
    return updated;
  }

  // --- Role Notifications & Live SSE ---

  @override
  Future<NotificationFeedModel> listNotifications({int limit = 50}) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    final clamped = limit.clamp(1, 100);
    final scoped = _scopedMockNotifications();
    final unread = scoped.where((item) => !item.isRead).length;
    return NotificationFeedModel(
      items: scoped.take(clamped).toList(),
      unreadCount: unread,
    );
  }

  @override
  Future<void> markNotificationRead(String id) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    final exists = _scopedMockNotifications().any((item) => item.id == id);
    if (!exists) {
      throw const NexusApiException(404, 'Notification not found.');
    }
    _readNotificationIdsByActor
        .putIfAbsent(_notificationActorKey(), () => <String>{})
        .add(id);
  }

  @override
  Future<int> markAllNotificationsRead() async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    final readSet = _readNotificationIdsByActor.putIfAbsent(
      _notificationActorKey(),
      () => <String>{},
    );
    var count = 0;
    for (final item in _scopedMockNotifications()) {
      if (!item.isRead && readSet.add(item.id)) {
        count++;
      }
    }
    return count;
  }

  @override
  Stream<RoleNotificationModel>? openNotificationStream({
    required CancelToken cancelToken,
    void Function()? onOpen,
  }) =>
      null;

  // --- Push Device Tokens ---

  @visibleForTesting
  String? pushTokenOwner(String token) => _pushTokens[token.trim()]?.actorKey;

  @override
  Future<void> registerPushToken(
    String token, {
    String platform = 'android',
  }) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    final trimmed = token.trim();
    if (trimmed.length < 20 ||
        trimmed.length > 512 ||
        RegExp(r'\s').hasMatch(trimmed)) {
      throw const NexusApiException(400, 'Invalid device push token.');
    }
    final normalizedPlatform = platform.trim().isEmpty
        ? 'android'
        : platform.trim().toLowerCase();
    if (normalizedPlatform != 'android' &&
        normalizedPlatform != 'ios' &&
        normalizedPlatform != 'web') {
      throw const NexusApiException(400, 'Unsupported push token platform.');
    }
    _pushTokens[trimmed] = (
      actorKey: _notificationActorKey(),
      platform: normalizedPlatform,
    );
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    if (!_session.isAuthenticated) {
      throw const NexusApiException(401, 'Authenticated session required.');
    }
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw const NexusApiException(400, 'Device push token is required.');
    }
    final existing = _pushTokens[trimmed];
    if (existing != null && existing.actorKey == _notificationActorKey()) {
      _pushTokens.remove(trimmed);
    }
  }
}
