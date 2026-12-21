import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';

/// Live HTTP implementation of [NexusRepository] backed by ASP.NET Core Minimal API.
class LiveNexusRepository implements NexusRepository {
  LiveNexusRepository({NexusApiClient? client})
      : client = client ?? NexusApiClient();

  final NexusApiClient client;

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return const <String, dynamic>{};
  }

  List<Map<String, dynamic>> _asList(dynamic data) {
    if (data is! List) return const <Map<String, dynamic>>[];
    return data.map(_asMap).toList();
  }

  String _seg(String value) => Uri.encodeComponent(value.trim());

  // --- Auth & Session ---

  @override
  Future<SessionState> fetchSession() async {
    final map = await client.fetchSession();
    return SessionState.fromJson(map);
  }

  @override
  Future<SessionState> login(String username, String password) async {
    await client.postJson(
      '/login',
      data: {
        'username': username.trim(),
        'password': password,
      },
    );
    client.clearCsrfToken();
    final session = await fetchSession();
    if (!session.isAuthenticated) {
      throw const NexusApiException(
        401,
        'Sign-in succeeded on server, but the session cookie was not persisted. Check HTTP cookie settings.',
      );
    }
    return session;
  }

  @override
  Future<SessionState> logout() async {
    try {
      await client.postJson('/logout');
    } on NexusApiException catch (e) {
      if (e.statusCode != 401) rethrow;
    } finally {
      await client.cookieJar.deleteAll();
      client.clearCsrfToken();
    }
    return SessionState.anonymous;
  }

  // --- Staff Self-Service Profile & Password ---

  @override
  Future<StaffProfileModel> getStaffProfile() async {
    final raw = await client.getJson('/me');
    return StaffProfileModel.fromJson(_asMap(raw));
  }

  @override
  Future<StaffProfileModel> updateStaffProfile({
    required String displayName,
  }) async {
    final raw = await client.putJson(
      '/me',
      data: {'displayName': displayName.trim()},
    );
    return StaffProfileModel.fromJson(_asMap(raw));
  }

  @override
  Future<void> changeStaffPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await client.postJson(
      '/me/password',
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    client.advanceSessionEpoch();
    client.clearCsrfToken();
  }

  // --- Public (Zero-PII) ---

  @override
  Future<List<ServicePlanModel>> listPublicPlans() async {
    final raw = await client.getJson('/public/plans');
    return _asList(raw).map(NexusJsonMappers.servicePlanFromJson).toList();
  }

  @override
  Future<List<CityModel>> listPublicCities() async {
    final raw = await client.getJson('/public/cities');
    return _asList(raw).map(NexusJsonMappers.cityFromJson).toList();
  }

  @override
  Future<List<PublicEquipmentModel>> listPublicEquipment() async {
    final raw = await client.getJson('/public/equipment');
    return _asList(raw).map(PublicEquipmentModel.fromJson).toList();
  }

  // --- Authenticated Catalog ---

  @override
  Future<List<CityModel>> listCities() async {
    final raw = await client.getJson('/cities');
    return _asList(raw).map(NexusJsonMappers.cityFromJson).toList();
  }

  @override
  Future<List<ServicePlanModel>> listPlans() async {
    final raw = await client.getJson('/plans');
    return _asList(raw).map(NexusJsonMappers.servicePlanFromJson).toList();
  }

  @override
  Future<List<EquipmentModel>> listEquipmentStock() async {
    final raw = await client.getJson('/technical/equipment');
    return _asList(raw).map(NexusJsonMappers.equipmentFromJson).toList();
  }

  @override
  Future<List<EquipmentDemandModel>> listEquipmentDemand() async {
    final raw = await client.getJson('/admin/equipment-demand');
    return _asList(raw).map(EquipmentDemandModel.fromJson).toList();
  }

  // --- Customer Portal ---

  @override
  Future<CustomerProfileModel> getCustomerProfile() async {
    final raw = await client.getJson('/customer/profile');
    return CustomerProfileModel.fromJson(_asMap(raw));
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
    final raw = await client.putJson(
      '/customer/profile',
      data: {
        'name': name.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'cityCode': cityCode.trim(),
        'email': (email != null && email.trim().isNotEmpty) ? email.trim() : null,
        'contactPerson':
            (contactPerson != null && contactPerson.trim().isNotEmpty)
                ? contactPerson.trim()
                : null,
        'taxId': (taxId != null && taxId.trim().isNotEmpty) ? taxId.trim() : null,
        if (customerType != null && customerType.trim().isNotEmpty)
          'customerType': customerType.trim(),
      },
    );
    return CustomerProfileModel.fromJson(_asMap(raw));
  }

  @override
  Future<void> changeCustomerPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await client.postJson(
      '/customer/password',
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    client.advanceSessionEpoch();
    client.clearCsrfToken();
  }

  @override
  Future<List<OrderModel>> listCustomerOrders() async {
    final raw = await client.getJson('/customer/orders');
    return _asList(raw).map(NexusJsonMappers.orderFromJson).toList();
  }

  @override
  Future<OrderDetailModel> getCustomerOrderDetail(String code) async {
    final raw = await client.getJson('/customer/orders/${_seg(code)}');
    return OrderDetailModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> getCustomerOrderWorkflow(String code) async {
    final raw = await client.getJson('/customer/orders/${_seg(code)}/workflow');
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderFeedbackItem> submitCustomerOrderFeedback(
    String code, {
    required int rating,
    required String comment,
  }) async {
    final raw = await client.postJson(
      '/customer/orders/${_seg(code)}/feedback',
      data: {
        'rating': rating,
        'comment': comment.trim(),
      },
    );
    return OrderFeedbackItem.fromJson(_asMap(raw));
  }

  @override
  Future<List<ConnectionModel>> listCustomerConnections() async {
    final raw = await client.getJson('/customer/connections');
    return _asList(raw).map(NexusJsonMappers.connectionFromJson).toList();
  }

  @override
  Future<List<BillingAccountModel>> listCustomerBilling() async {
    final billingFuture = client.getJson('/customer/billing');
    final depositsFuture = listCustomerDeposits().catchError(
      (_) => const <DepositLedgerModel>[],
    );
    final results = await Future.wait<dynamic>([billingFuture, depositsFuture]);
    final accounts = _asList(results[0])
        .map(NexusJsonMappers.billingAccountFromJson)
        .toList();
    final deposits = results[1] as List<DepositLedgerModel>;
    return _enrichBillingWithDeposits(accounts, deposits);
  }

  List<BillingAccountModel> _enrichBillingWithDeposits(
    List<BillingAccountModel> accounts,
    List<DepositLedgerModel> deposits,
  ) {
    if (deposits.isEmpty) return accounts;
    final byOrder = {for (final d in deposits) d.orderCode: d};
    return accounts.map((acc) {
      final dep = byOrder[acc.orderCode];
      if (dep == null) return acc;
      return acc.copyWith(depositHeld: dep.balanceHeld);
    }).toList();
  }

  @override
  Future<PayPalOrderModel> createPayPalOrder(
    String accountId, {
    int? invoiceId,
    int? returnPort,
  }) async {
    final raw = await client.postJson(
      '/customer/billing/${_seg(accountId)}/paypal/orders',
      loopbackPort: returnPort,
      receiveTimeout: const Duration(seconds: 65),
      data: invoiceId != null ? {'invoiceId': invoiceId} : null,
    );
    return PayPalOrderModel.fromJson(_asMap(raw));
  }

  @override
  Future<PayPalCaptureModel> capturePayPalOrder(
    String accountId, {
    required String payPalOrderId,
    int? invoiceId,
  }) async {
    final raw = await client.postJson(
      '/customer/billing/${_seg(accountId)}/paypal/capture',
      receiveTimeout: const Duration(seconds: 90),
      data: {
        'payPalOrderId': payPalOrderId.trim(),
        'invoiceId': ?invoiceId,
      },
    );
    return PayPalCaptureModel.fromJson(_asMap(raw));
  }

  @override
  Future<List<DepositLedgerModel>> listCustomerDeposits() async {
    final raw = await client.getJson('/customer/deposits');
    return _asList(raw).map(NexusJsonMappers.depositFromJson).toList();
  }

  @override
  Future<List<PlanChangeRequestModel>> listCustomerPlanChanges() async {
    final raw = await client.getJson('/customer/plan-changes');
    return _asList(raw).map(NexusJsonMappers.planChangeFromJson).toList();
  }

  @override
  Future<PlanChangeRequestModel> submitCustomerPlanChange({
    required int connectionId,
    required int targetPlanId,
    String? note,
  }) async {
    final raw = await client.postJson(
      '/customer/plan-changes',
      data: {
        'connectionId': connectionId,
        'targetPlanId': targetPlanId,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return NexusJsonMappers.planChangeFromJson(_asMap(raw));
  }

  // --- 8-Step TechLead Order Workflow ---

  @override
  Future<OrderWorkflowModel> getOrderWorkflow(String code) async {
    final raw = await client.getJson('/orders/${_seg(code)}/workflow');
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<List<OrderWorkflowModel>> listBillingConfirmations({
    String? stage,
    String? query,
  }) async {
    final raw = await client.getJson(
      '/billing/workflow-confirmations',
      queryParameters: {
        'stage': stage,
        'q': query,
      },
    );
    return _asList(raw).map(OrderWorkflowModel.fromJson).toList();
  }

  @override
  Future<List<OrderWorkflowModel>> listTechnicalWorkflowQueue({
    String? stage,
    String? query,
  }) async {
    final raw = await client.getJson(
      '/technical/workflow-queue',
      queryParameters: {
        'stage': stage,
        'q': query,
      },
    );
    return _asList(raw).map(OrderWorkflowModel.fromJson).toList();
  }

  @override
  Future<List<OrderWorkflowModel>> listTechLeadWorkflowQueue({
    String? stage,
    String? query,
  }) async {
    final raw = await client.getJson(
      '/tech-lead/workflow-queue',
      queryParameters: {
        'stage': stage,
        'q': query,
      },
    );
    return _asList(raw).map(OrderWorkflowModel.fromJson).toList();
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
    final raw = await client.postJson(
      '/orders/${_seg(code)}/initial-payment',
      data: {
        'amount': amount,
        'operationId': operationId ?? generateOperationId('DEP'),
        'method': method,
        'reference': reference.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> confirmInitialPayment(
    String code, {
    String? note,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/initial-payment/confirm',
      data: (note != null && note.trim().isNotEmpty)
          ? {'note': note.trim()}
          : null,
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> rejectInitialPayment(
    String code, {
    required String reason,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/initial-payment/reject',
      data: {'reason': reason.trim()},
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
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
    final raw = await client.postPayloadWithOptionalFile(
      '/orders/${_seg(code)}/survey-report',
      payload: {
        'distanceMeters': ?distanceMeters,
        'distanceOk': distanceOk,
        'serverAvailable': serverAvailable,
        'landlineFeasible': ?landlineFeasible,
        'recommendedProductId': ?recommendedProductId,
        'proposedEquipmentFee': proposedEquipmentFee,
        'proposedInstallationFee': proposedInstallationFee,
        if (siteNotes != null && siteNotes.trim().isNotEmpty)
          'siteNotes': siteNotes.trim(),
        if (materials.isNotEmpty)
          'materials': materials.map((m) => m.toJson()).toList(),
      },
      fileBytes: attachmentBytes,
      fileName: attachmentFileName,
      contentType: attachmentContentType,
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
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
    final raw = await client.postJson(
      '/orders/${_seg(code)}/survey-report/review',
      data: {
        'decision': decision,
        'approvedEquipmentFee': approvedEquipmentFee,
        'approvedInstallationFee': approvedInstallationFee,
        if (reviewNote != null && reviewNote.trim().isNotEmpty)
          'reviewNote': reviewNote.trim(),
        if (materials.isNotEmpty)
          'materials': materials.map((m) => m.toJson()).toList(),
      },
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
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
    final raw = await client.postJson(
      '/orders/${_seg(code)}/final-payment',
      data: {
        'amount': amount,
        'operationId': operationId ?? generateOperationId('ADJ'),
        'method': method,
        'reference': reference.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> confirmFinalPayment(
    String code, {
    String? note,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/final-payment/confirm',
      data: (note != null && note.trim().isNotEmpty)
          ? {'note': note.trim()}
          : null,
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> rejectFinalPayment(
    String code, {
    required String reason,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/final-payment/reject',
      data: {'reason': reason.trim()},
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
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
    final raw = await client.postJson(
      '/orders/${_seg(code)}/final-payment/refund',
      data: {
        'amount': amount,
        'operationId': operationId ?? generateOperationId('RF2'),
        'method': method,
        'reference': reference.trim(),
        'note': note.trim(),
      },
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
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
    final raw = await client.postPayloadWithOptionalFile(
      '/orders/${_seg(code)}/installation-report',
      payload: {
        'assignedProductId': ?assignedProductId,
        if (serialNumber != null && serialNumber.trim().isNotEmpty)
          'serialNumber': serialNumber.trim(),
        'equipmentQuantity': ?equipmentQuantity,
        if (portOrLineCode != null && portOrLineCode.trim().isNotEmpty)
          'portOrLineCode': portOrLineCode.trim(),
        'signalTestPassed': signalTestPassed,
        'measuredSpeedKbps': ?measuredSpeedKbps,
        if (signalNote != null && signalNote.trim().isNotEmpty)
          'signalNote': signalNote.trim(),
        'customerRepresentative': customerRepresentative.trim(),
        'customerAccepted': customerAccepted,
        if (handoverNote != null && handoverNote.trim().isNotEmpty)
          'handoverNote': handoverNote.trim(),
        if (materials.isNotEmpty)
          'materials': materials.map((m) => m.toJson()).toList(),
      },
      fileBytes: attachmentBytes,
      fileName: attachmentFileName,
      contentType: attachmentContentType,
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderWorkflowModel> reviewInstallationReport(
    String code, {
    required String decision,
    String? reviewNote,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/installation-report/review',
      data: {
        'decision': decision,
        if (reviewNote != null && reviewNote.trim().isNotEmpty)
          'reviewNote': reviewNote.trim(),
      },
    );
    return OrderWorkflowModel.fromJson(_asMap(raw));
  }

  @override
  Future<Uint8List> fetchDocumentBytes(int documentId) =>
      client.getBytes('/documents/$documentId/download?inline=true');

  // --- Technical Connections Lifecycle ---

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
    final trimmedQ = query?.trim();
    final boundedQ = (trimmedQ == null || trimmedQ.isEmpty)
        ? null
        : (trimmedQ.length > 120 ? trimmedQ.substring(0, 120) : trimmedQ);
    final trimmedStatus = status?.trim();
    final effectiveStatus = (trimmedStatus == null ||
            trimmedStatus.isEmpty ||
            trimmedStatus.toUpperCase() == 'ALL')
        ? null
        : trimmedStatus;
    final trimmedFrom = fromDate?.trim();
    final trimmedTo = toDate?.trim();
    final raw = await client.getJson(
      '/connections',
      queryParameters: {
        'q': boundedQ,
        'status': effectiveStatus,
        'serviceType': serviceType,
        'cityCode': cityCode,
        if (overdueOnly) 'overdueOnly': true,
        if (trimmedFrom != null && trimmedFrom.isNotEmpty)
          'fromDate': trimmedFrom,
        if (trimmedTo != null && trimmedTo.isNotEmpty) 'toDate': trimmedTo,
        'pageSize': 500,
      },
    );
    return _asList(raw).map(NexusJsonMappers.connectionFromJson).toList();
  }

  @override
  Future<ConnectionModel> suspendConnection(
    String accountId, {
    required String reason,
  }) async {
    final raw = await client.postJson(
      '/technical/connections/${_seg(accountId)}/suspend',
      data: {'reason': reason.trim()},
    );
    return NexusJsonMappers.connectionFromJson(_asMap(raw));
  }

  @override
  Future<ConnectionModel> reactivateConnection(String accountId) async {
    final raw = await client.postJson(
      '/technical/connections/${_seg(accountId)}/reactivate',
    );
    return NexusJsonMappers.connectionFromJson(_asMap(raw));
  }

  @override
  Future<ConnectionModel> terminateConnection(
    String accountId, {
    String? note,
  }) async {
    final raw = await client.postJson(
      '/technical/connections/${_seg(accountId)}/terminate',
      data: (note != null && note.trim().isNotEmpty)
          ? {'note': note.trim()}
          : null,
    );
    return NexusJsonMappers.connectionFromJson(_asMap(raw));
  }

  // --- Connection Lifecycle Change Requests ---

  @override
  Future<List<ConnectionLifecycleRequestModel>> listLifecycleRequests({
    String? status,
    String? action,
    int? connectionId,
  }) async {
    final raw = await client.getJson(
      '/lifecycle-requests',
      queryParameters: {
        'status': status,
        'action': action,
        'connectionId': connectionId,
      },
    );
    return _asList(raw)
        .map(ConnectionLifecycleRequestModel.fromJson)
        .toList();
  }

  @override
  Future<ConnectionLifecycleRequestModel> submitLifecycleRequest({
    required int connectionId,
    required String action,
    String? reason,
  }) async {
    final raw = await client.postJson(
      '/lifecycle-requests',
      data: {
        'connectionId': connectionId,
        'action': action.trim(),
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return ConnectionLifecycleRequestModel.fromJson(_asMap(raw));
  }

  @override
  Future<ConnectionLifecycleRequestModel> approveLifecycleRequest(
    int id, {
    String? note,
  }) async {
    final raw = await client.postJson(
      '/lifecycle-requests/$id/approve',
      data: (note != null && note.trim().isNotEmpty)
          ? {'note': note.trim()}
          : null,
    );
    return ConnectionLifecycleRequestModel.fromJson(_asMap(raw));
  }

  @override
  Future<ConnectionLifecycleRequestModel> rejectLifecycleRequest(
    int id, {
    String? note,
  }) async {
    final raw = await client.postJson(
      '/lifecycle-requests/$id/reject',
      data: (note != null && note.trim().isNotEmpty)
          ? {'note': note.trim()}
          : null,
    );
    return ConnectionLifecycleRequestModel.fromJson(_asMap(raw));
  }

  // --- Retail ---

  @override
  Future<List<CustomerModel>> listCustomers({String? query}) async {
    final raw = await client.getJson(
      '/customers',
      queryParameters: {'q': query, 'pageSize': 500},
    );
    return _asList(raw).map(NexusJsonMappers.customerFromJson).toList();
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
    final raw = await client.postJson(
      '/customers',
      data: {
        'name': name.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'cityCode': cityCode.trim(),
        if (taxId != null && taxId.trim().isNotEmpty) 'taxId': taxId.trim(),
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (contactPerson != null && contactPerson.trim().isNotEmpty)
          'contactPerson': contactPerson.trim(),
        if (customerType != null && customerType.trim().isNotEmpty)
          'customerType': customerType.trim(),
        if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
        'createPortalLogin': createPortalLogin,
      },
    );
    return NexusJsonMappers.customerFromJson(_asMap(raw));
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
    final raw = await client.putJson(
      '/customers/$id',
      data: {
        'name': name.trim(),
        'phone': phone.trim(),
        'address': address.trim(),
        'cityCode': cityCode.trim(),
        'taxId': (taxId != null && taxId.trim().isNotEmpty) ? taxId.trim() : null,
        'email': (email != null && email.trim().isNotEmpty) ? email.trim() : null,
        'contactPerson':
            (contactPerson != null && contactPerson.trim().isNotEmpty)
                ? contactPerson.trim()
                : null,
        if (customerType != null && customerType.trim().isNotEmpty)
          'customerType': customerType.trim(),
        if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
      },
    );
    return NexusJsonMappers.customerFromJson(_asMap(raw));
  }

  @override
  Future<CustomerPortalLoginModel> provisionCustomerPortalLogin(
    int customerId,
  ) async {
    final raw = await client.postJson('/customers/$customerId/portal-login');
    return CustomerPortalLoginModel.fromJson(_asMap(raw));
  }

  @override
  Future<CustomerPortalLoginModel> resetCustomerPortalPassword(
    int customerId,
  ) async {
    final raw = await client.postJson(
      '/customers/$customerId/portal-login/reset-password',
    );
    return CustomerPortalLoginModel.fromJson(_asMap(raw));
  }

  @override
  Future<List<ServiceRequestModel>> listPendingRequests() async {
    final raw = await client.getJson('/requests');
    return _asList(raw).map(NexusJsonMappers.serviceRequestFromJson).toList();
  }

  @override
  Future<ServiceRequestModel> createRequest({
    required int customerId,
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    int? requestedProductId,
  }) async {
    final raw = await client.postJson(
      '/requests',
      data: {
        'customerId': customerId,
        'planId': planId,
        'hasNexusLandline': hasNexusLandline,
        'connectionCount': connectionCount,
        'requestedProductId': ?requestedProductId,
      },
    );
    return NexusJsonMappers.serviceRequestFromJson(_asMap(raw));
  }

  @override
  Future<OrderModel> confirmRequest(int requestId) async {
    final raw = await client.postJson('/requests/$requestId/confirm');
    return NexusJsonMappers.orderFromJson(_asMap(raw));
  }

  @override
  Future<void> deletePendingRequest(int requestId) async {
    await client.deleteJson('/requests/$requestId');
  }

  @override
  Future<OrderModel> createWalkInOrder({
    required int customerId,
    required int planId,
    required bool hasNexusLandline,
    int connectionCount = 1,
    int? requestedProductId,
  }) async {
    final raw = await client.postJson(
      '/orders',
      data: {
        'customerId': customerId,
        'planId': planId,
        'hasNexusLandline': hasNexusLandline,
        'connectionCount': connectionCount,
        'requestedProductId': ?requestedProductId,
      },
    );
    return NexusJsonMappers.orderFromJson(_asMap(raw));
  }

  @override
  Future<List<OrderModel>> listOrders({String? code, String? status}) async {
    final raw = await client.getJson(
      '/orders/search',
      queryParameters: {
        'code': code,
        'status': status,
        'pageSize': 500,
      },
    );
    return _asList(raw).map(NexusJsonMappers.orderFromJson).toList();
  }

  @override
  Future<OrderDetailModel> getOrderDetail(String code) async {
    final raw = await client.getJson('/orders/${_seg(code)}');
    return OrderDetailModel.fromJson(_asMap(raw));
  }

  @override
  Future<OrderModel> cancelOrder(String code, {required String reason}) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/cancel',
      data: {'reason': reason.trim()},
    );
    return NexusJsonMappers.orderFromJson(_asMap(raw));
  }

  @override
  Future<OrderFeedbackItem> submitOrderFeedback(
    String code, {
    required int rating,
    required String comment,
  }) async {
    final raw = await client.postJson(
      '/orders/${_seg(code)}/feedback',
      data: {
        'rating': rating,
        'comment': comment.trim(),
      },
    );
    return OrderFeedbackItem.fromJson(_asMap(raw));
  }

  @override
  Future<List<BillingAccountModel>> listRetailBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) async {
    final billingFuture = client.getJson(
      '/retail/billing/accounts',
      queryParameters: {
        'q': query,
        'status': status,
        'cityCode': cityCode,
        'pageSize': 500,
      },
    );
    final depositsFuture = listDeposits().catchError(
      (_) => const <DepositLedgerModel>[],
    );
    final results = await Future.wait<dynamic>([billingFuture, depositsFuture]);
    final accounts = _asList(results[0])
        .map(NexusJsonMappers.billingAccountFromJson)
        .toList();
    final deposits = results[1] as List<DepositLedgerModel>;
    return _enrichBillingWithDeposits(accounts, deposits);
  }

  @override
  Future<BillingAccountModel> recordRetailPayment(
    String accountId, {
    double? amount,
    int? invoiceId,
    String? method,
    String? reference,
    String? note,
    String? operationId,
  }) async {
    final raw = await client.postJson(
      '/retail/billing/accounts/${_seg(accountId)}/payment',
      data: {
        'amount': ?amount,
        'invoiceId': ?invoiceId,
        if (method != null && method.trim().isNotEmpty) 'method': method.trim(),
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'operationId': operationId ?? generateOperationId('RETPAY'),
      },
    );
    return NexusJsonMappers.billingAccountFromJson(_asMap(raw));
  }

  // --- Billing & Deposits ---

  @override
  Future<List<BillingAccountModel>> listBillingAccounts({
    String? query,
    String? status,
    String? cityCode,
  }) async {
    final billingFuture = client.getJson(
      '/billing/accounts',
      queryParameters: {
        'q': query,
        'status': status,
        'cityCode': cityCode,
        'pageSize': 500,
      },
    );
    final depositsFuture = listDeposits().catchError(
      (_) => const <DepositLedgerModel>[],
    );
    final results = await Future.wait<dynamic>([billingFuture, depositsFuture]);
    final accounts = _asList(results[0])
        .map(NexusJsonMappers.billingAccountFromJson)
        .toList();
    final deposits = results[1] as List<DepositLedgerModel>;
    return _enrichBillingWithDeposits(accounts, deposits);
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
    final raw = await client.postJson(
      '/billing/accounts/${_seg(accountId)}',
      data: {
        'localMinutes': localMinutes,
        'stdMinutes': stdMinutes,
        'mobileMinutes': (mobileMinutes ?? 0).toDouble(),
        'equipmentFee': equipmentFee,
        if (periodStart != null && periodStart.trim().isNotEmpty)
          'periodStart': periodStart.trim(),
        if (periodEnd != null && periodEnd.trim().isNotEmpty)
          'periodEnd': periodEnd.trim(),
      },
    );
    return NexusJsonMappers.billingAccountFromJson(_asMap(raw));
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
  }) async {
    final raw = await client.postJson(
      '/billing/accounts/${_seg(accountId)}/payment',
      data: {
        'amount': ?amount,
        'invoiceId': ?invoiceId,
        if (method != null && method.trim().isNotEmpty) 'method': method.trim(),
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'operationId': operationId ?? generateOperationId('BILPAY'),
      },
    );
    return NexusJsonMappers.billingAccountFromJson(_asMap(raw));
  }

  @override
  Future<BillingAccountModel> reversePayment(
    int paymentId, {
    required String reason,
  }) async {
    final raw = await client.postJson(
      '/billing/payments/$paymentId/reverse',
      data: {'reason': reason.trim()},
    );
    return NexusJsonMappers.billingAccountFromJson(_asMap(raw));
  }

  @override
  Future<List<DepositLedgerModel>> listDeposits({String? query}) async {
    final raw = await client.getJson(
      '/deposits',
      queryParameters: {'q': query},
    );
    return _asList(raw).map(NexusJsonMappers.depositFromJson).toList();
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
    final raw = await client.postJson(
      '/deposits/${_seg(orderCode)}/collections',
      data: {
        'amount': amount,
        'operationId': operationId ?? generateOperationId('DEPCOL'),
        'method': method,
        'reference': reference.trim(),
        'note': note.trim(),
      },
    );
    return NexusJsonMappers.depositFromJson(_asMap(raw));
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
    final raw = await client.postJson(
      '/deposits/${_seg(orderCode)}/refunds',
      data: {
        'amount': amount,
        'operationId': operationId ?? generateOperationId('DEPREF'),
        'method': method,
        'reference': reference.trim(),
        'note': note.trim(),
      },
    );
    return NexusJsonMappers.depositFromJson(_asMap(raw));
  }

  // --- Admin & Plan Changes ---

  @override
  Future<List<StaffAccountModel>> listEmployees() async {
    final raw = await client.getJson('/employees');
    return _asList(raw).map(NexusJsonMappers.staffAccountFromJson).toList();
  }

  @override
  Future<List<PlanChangeRequestModel>> listPlanChanges({String? status}) async {
    final raw = await client.getJson(
      '/plan-changes',
      queryParameters: {'status': status},
    );
    return _asList(raw).map(NexusJsonMappers.planChangeFromJson).toList();
  }

  @override
  Future<PlanChangeRequestModel> approvePlanChange(
    int requestId, {
    String? reviewNote,
  }) async {
    final raw = await client.postJson(
      '/plan-changes/$requestId/approve',
      data: (reviewNote != null && reviewNote.trim().isNotEmpty)
          ? {'note': reviewNote.trim()}
          : null,
    );
    return NexusJsonMappers.planChangeFromJson(_asMap(raw));
  }

  @override
  Future<PlanChangeRequestModel> rejectPlanChange(
    int requestId, {
    String? reviewNote,
  }) async {
    final raw = await client.postJson(
      '/plan-changes/$requestId/reject',
      data: (reviewNote != null && reviewNote.trim().isNotEmpty)
          ? {'note': reviewNote.trim()}
          : null,
    );
    return NexusJsonMappers.planChangeFromJson(_asMap(raw));
  }

  // --- Role Notifications & Live SSE ---

  @override
  Future<NotificationFeedModel> listNotifications({int limit = 50}) async {
    final clamped = limit.clamp(1, 100);
    final raw = await client.getJson(
      '/notifications',
      queryParameters: {'limit': clamped},
    );
    return NexusJsonMappers.notificationFeedFromJson(_asMap(raw));
  }

  @override
  Future<void> markNotificationRead(String id) async {
    await client.postJson('/notifications/${_seg(id)}/read');
  }

  @override
  Future<int> markAllNotificationsRead() async {
    final raw = await client.postJson('/notifications/read-all');
    final map = _asMap(raw);
    final value = map['markedCount'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  @override
  Stream<RoleNotificationModel> openNotificationStream({
    required CancelToken cancelToken,
    void Function()? onOpen,
  }) async* {
    await for (final sse in client.openSseStream(
      '/notifications/stream',
      cancelToken: cancelToken,
      onOpen: onOpen,
    )) {
      if (sse.event != 'notification' || sse.data.trim().isEmpty) continue;
      try {
        final decoded = jsonDecode(sse.data);
        final item = NexusJsonMappers.notificationFromJson(_asMap(decoded));
        if (item.id.isNotEmpty &&
            item.role.isNotEmpty &&
            item.title.isNotEmpty) {
          yield item;
        }
      } catch (_) {
        // Ignore malformed SSE frames.
      }
    }
  }

  // --- Push Device Tokens ---

  @override
  Future<void> registerPushToken(
    String token, {
    String platform = 'android',
  }) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      throw const NexusApiException(400, 'Device push token is required.');
    }
    final normalizedPlatform = platform.trim().isEmpty
        ? 'android'
        : platform.trim().toLowerCase();
    await client.postJson(
      '/push-tokens',
      data: {
        'token': trimmed,
        'platform': normalizedPlatform,
      },
    );
  }

  @override
  Future<void> unregisterPushToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return;
    await client.postJson(
      '/push-tokens/unregister',
      data: {'token': trimmed},
    );
  }
}
