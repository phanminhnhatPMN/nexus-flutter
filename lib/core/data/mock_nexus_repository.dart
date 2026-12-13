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
  final List<StaffAccountModel> _employees = List.of(NexusMockData.staffAccounts);
  final List<OrderWorkflowModel> _workflowOrders = [];
  final Map<int, Uint8List> _documents = {};
  final Map<String, List<OrderFeedbackItem>> _feedbackByOrder = {};
  final List<RoleNotificationModel> _notifications = [];
  final Map<String, int?> _notificationCustomerIds = {};
  final Map<String, Set<String>> _readNotificationIdsByActor = {};
  final Map<String, ({String actorKey, String platform})> _pushTokens = {};
  int _nextDocId = 103;
  int _nextId = 900;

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
        overdueAmount: 1525.40,
      ),
      NexusMockData.connections[1],
      NexusMockData.connections[2],
    ]);

    _feedbackByOrder['B0000000001'] = const [
      OrderFeedbackItem(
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
    if (normalized == 'customer.demo') {
      _session = const SessionState(
        csrfToken: 'mock-csrf-token',
        username: 'customer.demo',
        displayName: 'Tran Minh B',
        role: 'Customer',
        customerId: 1,
        customerCode: 'CUS-000001',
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
      _session = SessionState(
        csrfToken: 'mock-csrf-token',
        username: emp.username,
        displayName: emp.displayName,
        role: emp.role,
      );
      return _session;
    }

    if (normalized == _customerProfile.username.toLowerCase()) {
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
  Future<SessionState> registerCustomer({
    required String name,
    required String phone,
    required String address,
    required String cityCode,
    required String username,
    required String password,
    String? email,
    String? contactPerson,
    String? taxId,
    String? customerType,
  }) async {
    final newId = _customers.length + 1;
    final code = 'CUS-${newId.toString().padLeft(6, '0')}';
    final created = CustomerModel(
      id: newId,
      code: code,
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
      cityCode: cityCode.trim(),
      email: email?.trim() ?? '',
      customerType: customerType?.trim() ?? 'Individual',
      status: 'ACTIVE',
      taxId: taxId?.trim(),
      contactPerson: contactPerson?.trim(),
    );
    _customers.insert(0, created);
    _customerProfile = CustomerProfileModel(
      id: newId,
      code: code,
      name: created.name,
      phone: created.phone,
      address: created.address,
      cityCode: created.cityCode,
      taxId: created.taxId,
      email: created.email.isEmpty ? null : created.email,
      contactPerson: created.contactPerson,
      customerType: created.customerType,
      status: 'ACTIVE',
      username: username.trim().toLowerCase(),
      active: true,
    );
    _session = SessionState(
      csrfToken: 'mock-csrf-token',
      username: _customerProfile.username,
      displayName: _customerProfile.name,
      role: 'Customer',
      customerId: newId,
      customerCode: code,
    );
    return _session;
  }

  @override
  Future<SessionState> logout() async {
    _session = SessionState.anonymous;
    return _session;
  }

  // --- Public ---

  @override
  Future<List<ServicePlanModel>> listPublicPlans() async =>
      _plans.where((p) => p.active).toList();

  @override
  Future<List<CityModel>> listPublicCities() async => List.of(_cities);

  @override
  Future<List<PublicEquipmentModel>> listPublicEquipment() async => _equipment
      .where((e) => e.active)
      .map(
        (e) => PublicEquipmentModel(
          id: e.id,
          name: e.name,
          description: e.description,
          replacementPrice: e.replacementPrice,
        ),
      )
      .toList();

  @override
  Future<PublicTrackResult> trackOrder(String code) async {
    final q = code.trim().toUpperCase();
    final match = _orders.where((o) => o.code.toUpperCase() == q);
    if (match.isNotEmpty) {
      final o = match.first;
      return PublicTrackResult(
        type: 'order',
        id: o.code,
        orderId: o.code,
        serviceType: o.type,
        status: o.status,
        cityCode: o.cityCode,
        accountId: o.accountId,
      );
    }
    throw const NexusApiException(404, 'Order not found.');
  }

  @override
  Future<PublicTrackResult> trackAccount(String accountId) async {
    final q = accountId.trim().toUpperCase();
    final match = _connections.where((c) => c.accountId.toUpperCase() == q);
    if (match.isNotEmpty) {
      final c = match.first;
      return PublicTrackResult(
        type: 'account',
        id: c.accountId,
        orderId: c.orderCode,
        serviceType: c.type,
        status: c.status,
        cityCode: c.cityCode,
        accountId: c.accountId,
      );
    }
    throw const NexusApiException(404, 'Account not found.');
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
  Future<CustomerProfileModel> getCustomerProfile() async => _customerProfile;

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

    final cleanType = normalizeOptional(customerType) ??
        _customerProfile.customerType ??
        'Individual';
    final cleanEmail = normalizeOptional(email);
    final cleanContact =
        cleanType == 'Individual' ? null : normalizeOptional(contactPerson);
    final cleanTaxId =
        cleanType == 'Individual' ? null : normalizeOptional(taxId);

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
  Future<List<ServiceRequestModel>> listCustomerRequests() async =>
      _requests.where((r) => r.customerId == _customerProfile.id).toList();

  @override
  Future<ServiceRequestModel> createCustomerRequest({
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    String? address,
    String? cityCode,
    int? requestedProductId,
  }) async {
    final plan = _plans.firstWhere(
      (p) => p.id == planId,
      orElse: () => throw const NexusApiException(400, 'Select an active plan.'),
    );
    final prod = requestedProductId == null
        ? null
        : _equipment.where((e) => e.id == requestedProductId).firstOrNull;
    final req = ServiceRequestModel(
      id: 200 + _requests.length + 1,
      customerId: _customerProfile.id,
      customerName: _customerProfile.name,
      customerPhone: _customerProfile.phone,
      planId: plan.id,
      planName: plan.name,
      type: plan.type,
      cityCode: cityCode?.trim().isNotEmpty == true
          ? cityCode!.trim()
          : _customerProfile.cityCode,
      address: address?.trim().isNotEmpty == true
          ? address!.trim()
          : _customerProfile.address,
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
    final item = OrderFeedbackItem(
      id: DateTime.now().millisecondsSinceEpoch,
      rating: rating,
      comment: comment.trim(),
      createdAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
    );
    _feedbackByOrder.putIfAbsent(code, () => []).add(item);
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

  @override
  Future<BillingAccountModel> payCustomerInvoice(
    String accountId, {
    int? invoiceId,
    double? amount,
    String? note,
    String? operationId,
  }) =>
      _applyPayment(
        accountId,
        amount: amount,
        channel: 'CustomerPortal',
        actor: _session.username ?? 'customer.demo',
        note: note ?? 'Online portal payment',
      );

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
    final int? prodId = recommendedProductId;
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
    final prodId = assignedProductId ??
        (approvedSurvey != null
            ? approvedSurvey.recommendedProductId
            : w.requestedProductId);
    final prodName = prodId == null
        ? null
        : _equipment.where((e) => e.id == prodId).firstOrNull?.name;
    final report = InstallationReportModel(
      id: ++_nextId,
      version: w.installationReports.length + 1,
      assignedProductId: prodId,
      assignedProductName: prodName,
      serialNumber: serialNumber?.trim(),
      equipmentQuantity: equipmentQuantity ?? w.connectionCount,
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

  @override
  Future<List<ConnectionModel>> listConnections({
    String? query,
    String? status,
    String? serviceType,
    String? cityCode,
    bool overdueOnly = false,
  }) async {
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
      return matchesQ &&
          matchesStatus &&
          matchesType &&
          matchesCity &&
          matchesOverdue;
    }).toList();
  }

  @override
  Future<ConnectionModel> suspendConnection(
    String accountId, {
    required String reason,
  }) async {
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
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
    return updated;
  }

  @override
  Future<ConnectionModel> reactivateConnection(String accountId) async {
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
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
    return updated;
  }

  @override
  Future<ConnectionModel> terminateConnection(
    String accountId, {
    String? note,
  }) async {
    final idx = _connections.indexWhere((c) => c.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Connection not found.');
    final c = _connections[idx];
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
    return updated;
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
  }) async {
    final id = _customers.length + 1;
    final created = CustomerModel(
      id: id,
      code: 'CUS-${id.toString().padLeft(6, '0')}',
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
      cityCode: cityCode.trim(),
      email: email?.trim() ?? '',
      customerType: customerType?.trim() ?? 'Corporate',
      status: status?.trim() ?? 'ACTIVE',
      taxId: taxId?.trim(),
      contactPerson: contactPerson?.trim(),
    );
    _customers.insert(0, created);
    return created;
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
    final updated = CustomerModel(
      id: prev.id,
      code: prev.code,
      name: name.trim(),
      phone: phone.trim(),
      address: address.trim(),
      cityCode: cityCode.trim(),
      email: email?.trim() ?? '',
      customerType: customerType?.trim() ?? prev.customerType,
      status: status?.trim() ?? prev.status,
      taxId: taxId?.trim(),
      contactPerson: contactPerson?.trim(),
    );
    _customers[idx] = updated;
    return updated;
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
          needsReconciliation: d.needsReconciliation,
          connectionStatus: d.connectionStatus,
        );
      }
    }
    return updated;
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
        channel: 'CityOffice',
        actor: _session.username ?? 'billing.demo',
        note: note ?? 'City office collection',
        method: method ?? 'Cash',
        reference: reference,
      );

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
    if (d.needsReconciliation) {
      throw const NexusApiException(
        409,
        'Reconcile legacy deposit evidence before posting money.',
      );
    }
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
      lastUpdated: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      needsReconciliation: d.needsReconciliation,
      connectionStatus: d.connectionStatus,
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
    if (d.needsReconciliation) {
      throw const NexusApiException(
        409,
        'Reconcile legacy deposit evidence before posting money.',
      );
    }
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
      lastUpdated: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      needsReconciliation: d.needsReconciliation,
      connectionStatus: d.connectionStatus,
    );
    _deposits[idx] = updated;
    return updated;
  }

  // --- Admin Read-Only ---

  @override
  Future<List<StaffAccountModel>> listEmployees() async => List.of(_employees);

  @override
  Future<List<PlanChangeRequestModel>> listPlanChanges({String? status}) async {
    if (status == null || status.trim().isEmpty) return List.of(_planChanges);
    return _planChanges
        .where((p) => p.status.toLowerCase() == status.trim().toLowerCase())
        .toList();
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
      needsReconciliation: existing?.needsReconciliation ?? false,
      connectionStatus: nextConnStatus,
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
        needsReconciliation: d.needsReconciliation,
        connectionStatus: c.status,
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
          invoices: b.invoices,
          payments: b.payments,
          latestInvoiceId: b.latestInvoiceId,
          latestInvoiceNumber: b.latestInvoiceNumber,
          dueDate: b.dueDate,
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
          needsReconciliation: d.needsReconciliation,
          connectionStatus: d.connectionStatus,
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
    double? additionalChargeTotal,
    double? additionalChargePaid,
    bool? hasPendingStage2Payment,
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
      feedbackRating: prev.feedbackRating,
      feedbackComment: prev.feedbackComment,
      additionalChargeTotal:
          additionalChargeTotal ?? prev.additionalChargeTotal,
      additionalChargePaid: additionalChargePaid ?? prev.additionalChargePaid,
      hasPendingStage2Payment:
          hasPendingStage2Payment ?? prev.hasPendingStage2Payment,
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
    required String channel,
    required String actor,
    required String note,
    String method = 'Cash',
    String? reference,
  }) async {
    final idx = _billing.indexWhere((b) => b.accountId == accountId);
    if (idx < 0) throw const NexusApiException(404, 'Billing account not found.');
    final b = _billing[idx];
    final payAmount = roundUsd((amount ?? b.currentDue).clamp(0.0, b.currentDue));
    final nextPaid = roundUsd(b.currentPaid + payAmount);
    final nextDue = roundUsd((b.currentTotal - nextPaid).clamp(0.0, double.infinity));
    final nextStatus = nextDue <= 0 ? 'Paid' : 'PartiallyPaid';
    final payment = PaymentRecordModel(
      id: b.payments.length + 1,
      receiptCode: 'PAY-${(b.payments.length + 1).toString().padLeft(10, '0')}',
      invoiceNumber: b.latestInvoiceNumber ??
          (b.invoices.isNotEmpty ? b.invoices.first.invoiceNumber : 'INV-CURRENT'),
      amount: payAmount,
      paidAt: formatUtcLabel(DateTime.now().toUtc().toIso8601String()),
      channel: channel,
      actor: actor,
      note: note,
      method: method,
      reference: reference,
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
      invoices: b.invoices,
      payments: [payment, ...b.payments],
      latestInvoiceId: b.latestInvoiceId,
      latestInvoiceNumber: b.latestInvoiceNumber,
      dueDate: b.dueDate,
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
