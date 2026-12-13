import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';

/// Unified repository contract for Nexus Service Marketing System (Live API & Mock).
abstract class NexusRepository {
  // --- Auth & Session ---
  Future<SessionState> fetchSession();

  Future<SessionState> login(String username, String password);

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
  });

  Future<SessionState> logout();

  // --- Public (Zero-PII) ---
  Future<List<ServicePlanModel>> listPublicPlans();

  Future<List<CityModel>> listPublicCities();

  Future<List<PublicEquipmentModel>> listPublicEquipment();

  Future<PublicTrackResult> trackOrder(String code);

  Future<PublicTrackResult> trackAccount(String accountId);

  // --- Authenticated Catalog ---
  Future<List<CityModel>> listCities();

  Future<List<ServicePlanModel>> listPlans();

  Future<List<EquipmentModel>> listEquipmentStock();

  Future<List<EquipmentDemandModel>> listEquipmentDemand();

  // --- Customer Portal ---
  Future<CustomerProfileModel> getCustomerProfile();

  Future<CustomerProfileModel> updateCustomerProfile({
    required String name,
    required String phone,
    required String address,
    required String cityCode,
    String? email,
    String? contactPerson,
    String? taxId,
    String? customerType,
  });

  Future<List<ServiceRequestModel>> listCustomerRequests();

  Future<ServiceRequestModel> createCustomerRequest({
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    String? address,
    String? cityCode,
    int? requestedProductId,
  });

  Future<List<OrderModel>> listCustomerOrders();

  Future<OrderDetailModel> getCustomerOrderDetail(String code);

  Future<OrderWorkflowModel> getCustomerOrderWorkflow(String code);

  Future<OrderFeedbackItem> submitCustomerOrderFeedback(
    String code, {
    required int rating,
    required String comment,
  });

  Future<List<ConnectionModel>> listCustomerConnections();

  Future<List<BillingAccountModel>> listCustomerBilling();

  Future<BillingAccountModel> payCustomerInvoice(
    String accountId, {
    int? invoiceId,
    double? amount,
    String? note,
    String? operationId,
  });

  Future<List<DepositLedgerModel>> listCustomerDeposits();

  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges();

  Future<PlanChangeRequestModel> submitCustomerPlanChange({
    required int connectionId,
    required int targetPlanId,
    String? note,
  });

  // --- 8-Step TechLead Order Workflow ---
  Future<OrderWorkflowModel> getOrderWorkflow(String code);

  Future<List<OrderWorkflowModel>> listBillingConfirmations({
    String? stage,
    String? query,
  });

  Future<List<OrderWorkflowModel>> listTechnicalWorkflowQueue({
    String? stage,
    String? query,
  });

  Future<List<OrderWorkflowModel>> listTechLeadWorkflowQueue({
    String? stage,
    String? query,
  });

  Future<OrderWorkflowModel> submitInitialPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    String? note,
    String? operationId,
  });

  Future<OrderWorkflowModel> confirmInitialPayment(
    String code, {
    String? note,
  });

  Future<OrderWorkflowModel> rejectInitialPayment(
    String code, {
    required String reason,
  });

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
  });

  Future<OrderWorkflowModel> reviewSurveyReport(
    String code, {
    required String decision,
    double approvedEquipmentFee = 0,
    double approvedInstallationFee = 0,
    String? reviewNote,
    List<ReviewSurveyMaterialOverride> materials = const [],
  });

  Future<OrderWorkflowModel> submitFinalPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    String? note,
    String? operationId,
  });

  Future<OrderWorkflowModel> confirmFinalPayment(
    String code, {
    String? note,
  });

  Future<OrderWorkflowModel> rejectFinalPayment(
    String code, {
    required String reason,
  });

  Future<OrderWorkflowModel> refundFinalPayment(
    String code, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  });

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
  });

  Future<OrderWorkflowModel> reviewInstallationReport(
    String code, {
    required String decision,
    String? reviewNote,
  });

  Future<Uint8List> fetchDocumentBytes(int documentId);

  // --- Technical Connections Lifecycle ---
  Future<List<ConnectionModel>> listConnections({
    String? query,
    String? status,
    String? serviceType,
    String? cityCode,
    bool overdueOnly = false,
  });

  Future<ConnectionModel> suspendConnection(
    String accountId, {
    required String reason,
  });

  Future<ConnectionModel> reactivateConnection(String accountId);

  Future<ConnectionModel> terminateConnection(
    String accountId, {
    String? note,
  });

  // --- Retail ---
  Future<List<CustomerModel>> listCustomers({String? query});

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
  });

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
  });

  Future<List<ServiceRequestModel>> listPendingRequests();

  Future<ServiceRequestModel> createRequest({
    required int customerId,
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    int? requestedProductId,
  });

  Future<OrderModel> confirmRequest(int requestId);

  Future<List<OrderModel>> listOrders({String? code, String? status});

  Future<OrderDetailModel> getOrderDetail(String code);

  Future<OrderModel> cancelOrder(String code, {required String reason});

  Future<List<BillingAccountModel>> listRetailBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  });

  Future<BillingAccountModel> recordRetailPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    String? method,
    String? reference,
    String? note,
    String? operationId,
  });

  // --- Billing & Deposits ---
  Future<List<BillingAccountModel>> listBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  });

  Future<BillingAccountModel> createInvoice(
    String accountId, {
    double localMinutes = 0,
    double stdMinutes = 0,
    num? mobileMinutes,
    double equipmentFee = 0,
    String? periodStart,
    String? periodEnd,
  });

  Future<BillingAccountModel> recordBillingPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    String? method,
    String? reference,
    String? note,
    String? operationId,
  });

  Future<List<DepositLedgerModel>> listDeposits({String? query});

  Future<DepositLedgerModel> collectDeposit(
    String orderCode, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  });

  Future<DepositLedgerModel> refundDeposit(
    String orderCode, {
    required double amount,
    required String method,
    required String reference,
    required String note,
    String? operationId,
  });

  // --- Admin Read-Only ---
  Future<List<StaffAccountModel>> listEmployees();

  Future<List<PlanChangeRequestModel>> listPlanChanges({String? status});

  // --- Role Notifications & Live SSE ---
  Future<NotificationFeedModel> listNotifications({int limit = 50});

  Future<void> markNotificationRead(String id);

  Future<int> markAllNotificationsRead();

  /// Returns a live SSE stream of incoming notifications, or `null` when streaming is unavailable (e.g. mock mode).
  Stream<RoleNotificationModel>? openNotificationStream({
    required CancelToken cancelToken,
    void Function()? onOpen,
  });

  // --- Push Device Tokens ---
  Future<void> registerPushToken(String token, {String platform = 'android'});

  Future<void> unregisterPushToken(String token);
}
