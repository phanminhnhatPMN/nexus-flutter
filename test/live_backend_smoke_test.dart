import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_nexus_service/core/data/live_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';

const bool kRunLiveSmoke = bool.fromEnvironment('RUN_LIVE_SMOKE');
const bool kAllowDockerPort5168 = bool.fromEnvironment('ALLOW_DOCKER_PORT_5168');

/// Valid 1x1 PNG image bytes for multipart survey & installation attachment tests.
final Uint8List _kSamplePngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

LiveNexusRepository _newRepo() => LiveNexusRepository(
      client: NexusApiClient(baseUrl: kDefaultApiBaseUrl),
    );

String _fmtIsoDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

void main() {
  test(
    'Live backend end-to-end 8-step, reject/re-survey, Dial-Up/refund, billing payment & Admin read-only smoke test',
    () async {
      final targetUri = Uri.parse(kDefaultApiBaseUrl);
      if (targetUri.port == 5168 && !kAllowDockerPort5168) {
        fail(
          'Refusing to run live smoke test against Docker SQL Server port 5168 ($kDefaultApiBaseUrl). '
          'Pass --dart-define=API_BASE_URL=http://127.0.0.1:5178 against an isolated ephemeral SQLite backend '
          '(or --dart-define=ALLOW_DOCKER_PORT_5168=true to override).',
        );
      }

      // Dedicated per-role repositories (separate cookie jars) stay well within the 12/min login rate limit.
      final publicRepo = _newRepo();
      final customerRepo = _newRepo();
      final retailRepo = _newRepo();
      final billingRepo = _newRepo();
      final techRepo = _newRepo();
      final leadRepo = _newRepo();
      final adminRepo = _newRepo();

      // 0. Public endpoints
      final publicPlans = await publicRepo.listPublicPlans();
      final publicCities = await publicRepo.listPublicCities();
      final publicEquipment = await publicRepo.listPublicEquipment();
      expect(publicPlans, isNotEmpty);
      expect(publicCities, isNotEmpty);
      expect(publicEquipment, isNotEmpty);

      final broadbandPlan = publicPlans.firstWhere(
        (p) => p.type == ServiceType.broadband,
        orElse: () => publicPlans.first,
      );
      final dialUpPlan = publicPlans.firstWhere(
        (p) => p.type == ServiceType.dialUp,
        orElse: () => publicPlans.first,
      );
      final targetEquip = publicEquipment.firstWhere(
        (e) => e.inStock,
        orElse: () => publicEquipment.first,
      );
      expect(targetEquip.inStock, isTrue);
      final otherEquip = publicEquipment
          .where((e) => e.id != targetEquip.id)
          .firstOrNull;

      // Authenticate each role once (6 logins total)
      final custLogin =
          await customerRepo.login('customer.demo', 'Nexus-Demo-2026!');
      expect(custLogin.isAuthenticated, isTrue);
      final custProfile = await customerRepo.getCustomerProfile();

      final retailSession =
          await retailRepo.login('retail.demo', 'Nexus-Demo-2026!');
      expect(retailSession.nexusRole, NexusRole.retail);

      final billingSession =
          await billingRepo.login('billing.demo', 'Nexus-Demo-2026!');
      expect(billingSession.nexusRole, NexusRole.billing);

      final techSession =
          await techRepo.login('technical.demo', 'Nexus-Demo-2026!');
      expect(techSession.nexusRole, NexusRole.technical);

      final leadSession =
          await leadRepo.login('techlead.demo', 'Nexus-Demo-2026!');
      expect(leadSession.nexusRole, NexusRole.techLead);

      final adminSession =
          await adminRepo.login('admin.demo', 'Nexus-Demo-2026!');
      expect(adminSession.nexusRole, NexusRole.admin);

      // --- Part A: Full 8-step Bulk (2-line) Broadband atomic walk-in order with Stage 1 reject, Re-Survey, locked hardware, Stage 2 reject & Activation ---
      final confirmedOrder = await retailRepo.createWalkInOrder(
        customerId: custProfile.id,
        planId: broadbandPlan.id,
        hasNexusLandline: true,
        connectionCount: 2,
        requestedProductId: targetEquip.id,
      );
      final orderCode = confirmedOrder.code;
      expect(orderCode, hasLength(11));
      expect(confirmedOrder.status, 'Pending');
      expect(confirmedOrder.requestedProductId, targetEquip.id);
      expect(confirmedOrder.hasFeedback, isFalse);

      // Step 2a + 3a: Stage 1 submit -> Billing rejectInitialPayment -> back to Pending
      final initialWorkflow = await retailRepo.getOrderWorkflow(orderCode);
      final requiredDeposit =
          (initialWorkflow.depositRequired - initialWorkflow.depositCollected)
              .clamp(0.0, double.infinity);
      final afterStage1Submit1 = await retailRepo.submitInitialPayment(
        orderCode,
        amount: requiredDeposit,
        method: requiredDeposit > 0 ? 'Cash' : 'Waiver',
        reference: 'DEP1-$orderCode',
        note: 'Initial slip attempt',
      );
      expect(afterStage1Submit1.status, 'PendingInitialBilling');

      final initialQueue1 =
          await billingRepo.listBillingConfirmations(stage: 'initial');
      expect(initialQueue1.any((o) => o.code == orderCode), isTrue);

      final afterStage1Reject = await billingRepo.rejectInitialPayment(
        orderCode,
        reason: 'Slip reference unclear',
      );
      expect(afterStage1Reject.status, 'Pending');

      // Step 2b + 3b: Re-submit Stage 1 -> Billing confirmInitialPayment -> SurveyPending
      final afterStage1Submit2 = await retailRepo.submitInitialPayment(
        orderCode,
        amount: requiredDeposit,
        method: requiredDeposit > 0 ? 'Cash' : 'Waiver',
        reference: 'DEP2-$orderCode',
        note: 'Verified Stage 1 deposit',
      );
      expect(afterStage1Submit2.status, 'PendingInitialBilling');

      final afterStage1Confirm = await billingRepo.confirmInitialPayment(
        orderCode,
        note: 'Confirmed Stage 1 deposit',
      );
      expect(afterStage1Confirm.status, 'SurveyPending');

      // Step 4a + 5a: Technical Survey v1 -> TechLead fetchDocumentBytes + RejectedForResurvey -> SurveyPending
      final surveyQueue1 =
          await techRepo.listTechnicalWorkflowQueue(stage: 'survey');
      expect(surveyQueue1.any((o) => o.code == orderCode), isTrue);

      // Verify router lock in Step 4 survey when order selected requestedProductId.
      if (otherEquip != null) {
        await expectLater(
          () => techRepo.submitSurveyReport(
            orderCode,
            distanceMeters: 45,
            distanceOk: true,
            serverAvailable: true,
            recommendedProductId: otherEquip.id,
          ),
          throwsA(
            isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
          ),
        );
      }

      final surveyV1 = await techRepo.submitSurveyReport(
        orderCode,
        distanceMeters: 45,
        distanceOk: true,
        serverAvailable: true,
        recommendedProductId: targetEquip.id,
        proposedEquipmentFee: 20,
        proposedInstallationFee: 15,
        siteNotes: 'Site v1',
        materials: const [
          SurveyMaterialDraft(
            itemName: 'Fiber Drop Cable',
            unit: 'm',
            quantity: 30,
            unitPrice: 1.5,
          ),
        ],
        attachmentBytes: _kSamplePngBytes,
        attachmentFileName: 'site.png',
        attachmentContentType: 'image/png',
      );
      expect(surveyV1.status, 'SurveySubmitted');
      expect(surveyV1.latestSurvey?.attachmentDocumentId, isNotNull);

      final leadSurveys1 =
          await leadRepo.listTechLeadWorkflowQueue(stage: 'surveys');
      expect(leadSurveys1.any((o) => o.code == orderCode), isTrue);

      final surveyDocBytes = await leadRepo.fetchDocumentBytes(
        surveyV1.latestSurvey!.attachmentDocumentId!,
      );
      expect(surveyDocBytes.length, greaterThan(4));
      expect(surveyDocBytes.sublist(0, 4), [137, 80, 78, 71]);

      final afterResurvey = await leadRepo.reviewSurveyReport(
        orderCode,
        decision: 'RejectedForResurvey',
        reviewNote: 'Need meter photo',
      );
      expect(afterResurvey.status, 'SurveyPending');

      // Step 4b + 5b: Technical Survey v2 -> TechLead Approved w/ material override + 12.24% tax -> PendingFinalBilling
      final surveyV2 = await techRepo.submitSurveyReport(
        orderCode,
        distanceMeters: 46,
        distanceOk: true,
        serverAvailable: true,
        recommendedProductId: targetEquip.id,
        proposedEquipmentFee: 20,
        proposedInstallationFee: 15,
        siteNotes: 'Site v2 with meter photo',
        materials: const [
          SurveyMaterialDraft(
            itemName: 'Fiber Drop Cable',
            unit: 'm',
            quantity: 30,
            unitPrice: 1.5,
          ),
        ],
        attachmentBytes: _kSamplePngBytes,
        attachmentFileName: 'site_v2.png',
        attachmentContentType: 'image/png',
      );
      expect(surveyV2.status, 'SurveySubmitted');
      expect(surveyV2.latestSurvey?.version, 2);
      expect(surveyV2.latestSurvey?.materials, isNotEmpty);
      final mat = surveyV2.latestSurvey!.materials.first;

      final afterSurveyApprove = await leadRepo.reviewSurveyReport(
        orderCode,
        decision: 'Approved',
        approvedEquipmentFee: 25,
        approvedInstallationFee: 15,
        materials: [
          ReviewSurveyMaterialOverride(
            id: mat.id,
            approvedQuantity: 35,
            approvedUnitPrice: 1.5,
          ),
        ],
        reviewNote: 'Approved pricing',
      );
      expect(afterSurveyApprove.status, 'PendingFinalBilling');
      expect(afterSurveyApprove.additionalChargeTax, greaterThan(0));
      expect(afterSurveyApprove.additionalChargeTotal, greaterThan(0));
      final remainingExtra = afterSurveyApprove.additionalChargeRemaining;
      expect(remainingExtra, greaterThan(0));

      // Step 6a + 6b: Retail submitFinalPayment -> Billing rejectFinalPayment -> re-submit -> confirmFinalPayment
      await retailRepo.submitFinalPayment(
        orderCode,
        amount: remainingExtra,
        method: 'BankTransfer',
        reference: 'ADJ1-$orderCode',
        note: 'Stage 2 attempt 1',
      );
      final finalQueue1 =
          await billingRepo.listBillingConfirmations(stage: 'final');
      expect(finalQueue1.any((o) => o.code == orderCode), isTrue);

      final afterStage2Reject = await billingRepo.rejectFinalPayment(
        orderCode,
        reason: 'Transfer slip mismatch',
      );
      expect(afterStage2Reject.status, 'PendingFinalBilling');

      await retailRepo.submitFinalPayment(
        orderCode,
        amount: remainingExtra,
        method: 'BankTransfer',
        reference: 'ADJ2-$orderCode',
        note: 'Stage 2 verified transfer',
      );
      final afterFinalConfirm = await billingRepo.confirmFinalPayment(
        orderCode,
        note: 'Confirmed Stage 2 payment',
      );
      expect(afterFinalConfirm.status, 'ReadyForInstallation');

      // Step 7: Technical submitInstallationReport -> InstallationSubmitted
      final installQueue =
          await techRepo.listTechnicalWorkflowQueue(stage: 'installation');
      expect(installQueue.any((o) => o.code == orderCode), isTrue);

      // Verify locked equipment and connectionCount quantity in Step 7 install.
      if (otherEquip != null) {
        await expectLater(
          () => techRepo.submitInstallationReport(
            orderCode,
            assignedProductId: otherEquip.id,
            equipmentQuantity: 2,
            signalTestPassed: true,
            customerRepresentative: 'Tran Minh B',
            customerAccepted: true,
          ),
          throwsA(
            isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
          ),
        );
      }
      await expectLater(
        () => techRepo.submitInstallationReport(
          orderCode,
          assignedProductId: targetEquip.id,
          equipmentQuantity: 1,
          signalTestPassed: true,
          customerRepresentative: 'Tran Minh B',
          customerAccepted: true,
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      final serial = 'SN-E2E-${DateTime.now().millisecondsSinceEpoch}';
      final afterInstallSubmit = await techRepo.submitInstallationReport(
        orderCode,
        assignedProductId: targetEquip.id,
        serialNumber: serial,
        equipmentQuantity: 2,
        portOrLineCode: 'PORT-A1',
        signalTestPassed: true,
        measuredSpeedKbps: 2048,
        signalNote: 'Strong optical',
        customerRepresentative: 'Tran Minh B',
        customerAccepted: true,
        handoverNote: 'Signed',
        materials: const [
          InstallationMaterialDraft(
            itemName: 'Patch Cord',
            unit: 'pcs',
            quantity: 2,
          ),
        ],
        attachmentBytes: _kSamplePngBytes,
        attachmentFileName: 'handover.png',
        attachmentContentType: 'image/png',
      );
      expect(afterInstallSubmit.status, 'InstallationSubmitted');
      expect(
        afterInstallSubmit.latestInstallation?.attachmentDocumentId,
        isNotNull,
      );

      // Step 8: Tech-Lead fetchDocumentBytes + reviewInstallationReport(Approved) -> Connected + 16-char accountId
      final activationQueue =
          await leadRepo.listTechLeadWorkflowQueue(stage: 'activations');
      expect(activationQueue.any((o) => o.code == orderCode), isTrue);

      final installDocBytes = await leadRepo.fetchDocumentBytes(
        afterInstallSubmit.latestInstallation!.attachmentDocumentId!,
      );
      expect(installDocBytes.length, greaterThan(4));
      expect(installDocBytes.sublist(0, 4), [137, 80, 78, 71]);

      final activatedOrder = await leadRepo.reviewInstallationReport(
        orderCode,
        decision: 'Approved',
        reviewNote: 'Activated',
      );
      expect(activatedOrder.status, 'Connected');
      final accountId = activatedOrder.accountId;
      expect(accountId, isNotNull);
      expect(accountId!, hasLength(16));

      // --- Part B: Pending request deletion + Dial-Up (D, hasNexusLandline: false) -> Stage 2 -> Cancel -> Deposit + Stage 2 Refunds ---
      final disposableReq = await retailRepo.createRequest(
        customerId: custProfile.id,
        planId: broadbandPlan.id,
        hasNexusLandline: true,
        connectionCount: 1,
      );
      await retailRepo.deletePendingRequest(disposableReq.id);
      final remainingPending = await retailRepo.listPendingRequests();
      expect(remainingPending.any((r) => r.id == disposableReq.id), isFalse);

      final dialReq = await retailRepo.createRequest(
        customerId: custProfile.id,
        planId: dialUpPlan.id,
        hasNexusLandline: false,
        connectionCount: 1,
        requestedProductId: targetEquip.id,
      );
      expect(dialReq.type, ServiceType.dialUp);

      final dialOrder = await retailRepo.confirmRequest(dialReq.id);
      final dialCode = dialOrder.code;
      final dialWf0 = await retailRepo.getOrderWorkflow(dialCode);
      final dialDeposit =
          (dialWf0.depositRequired - dialWf0.depositCollected)
              .clamp(0.0, double.infinity);

      await retailRepo.submitInitialPayment(
        dialCode,
        amount: dialDeposit,
        method: dialDeposit > 0 ? 'Cash' : 'Waiver',
        reference: 'DEP-$dialCode',
        note: 'Dial-Up deposit',
      );
      await billingRepo.confirmInitialPayment(dialCode);

      await techRepo.submitSurveyReport(
        dialCode,
        distanceMeters: 30,
        distanceOk: true,
        serverAvailable: true,
        landlineFeasible: true,
        recommendedProductId: targetEquip.id,
        proposedEquipmentFee: 10,
        proposedInstallationFee: 10,
        siteNotes: 'Dial-Up landline feasibility confirmed.',
      );
      final dialApproved = await leadRepo.reviewSurveyReport(
        dialCode,
        decision: 'Approved',
        approvedEquipmentFee: 10,
        approvedInstallationFee: 10,
        reviewNote: 'Approved Dial-Up',
      );
      final dialStage2Due = dialApproved.additionalChargeRemaining;
      expect(dialStage2Due, greaterThan(0));

      await retailRepo.submitFinalPayment(
        dialCode,
        amount: dialStage2Due,
        method: 'BankTransfer',
        reference: 'ADJ-$dialCode',
        note: 'Dial-Up Stage 2 payment',
      );
      await billingRepo.confirmFinalPayment(dialCode);

      final cancelledDial = await retailRepo.cancelOrder(
        dialCode,
        reason: 'Customer cancelled before install',
      );
      expect(cancelledDial.status, 'Cancelled');

      if (dialDeposit > 0) {
        final refundedDep = await billingRepo.refundDeposit(
          dialCode,
          amount: dialDeposit,
          method: 'BankTransfer',
          reference: 'REFDEP-$dialCode',
          note: 'Refund cancelled order deposit',
        );
        expect(refundedDep.refundedAmount, dialDeposit);
      }

      final refundedStage2 = await billingRepo.refundFinalPayment(
        dialCode,
        amount: dialStage2Due,
        method: 'BankTransfer',
        reference: 'REFADJ-$dialCode',
        note: 'Refund cancelled Stage 2 payment',
      );
      expect(refundedStage2.additionalChargeRefunded, dialStage2Due);

      // --- Part C: Billing createInvoice (with +1 day shifted consecutive 2nd cycle) + recordBillingPayment & recordRetailPayment ('BankTransfer') ---
      final futureStart = DateTime.now().toUtc().add(const Duration(days: 60));
      final futureEnd = futureStart.add(const Duration(days: 30));
      final billedAcct1 = await billingRepo.createInvoice(
        accountId,
        localMinutes: 10,
        equipmentFee: 5,
        periodStart: _fmtIsoDate(futureStart),
        periodEnd: _fmtIsoDate(futureEnd),
      );
      expect(billedAcct1.isPayable, isTrue);
      expect(billedAcct1.currentDue, greaterThan(0));

      // Consecutive 2nd-cycle invoice using +1 day UTC shift from prior billingPeriodEndIso (no 409 overlap)
      final rawEndIso = billedAcct1.invoices.first.billingPeriodEndIso;
      expect(rawEndIso, isNotNull);
      final parsedEnd = DateTime.parse(rawEndIso!).toUtc();
      final isExactMidnight = parsedEnd.hour == 0 &&
          parsedEnd.minute == 0 &&
          parsedEnd.second == 0 &&
          parsedEnd.millisecond == 0 &&
          parsedEnd.microsecond == 0;
      final baseUtc = DateTime.utc(parsedEnd.year, parsedEnd.month, parsedEnd.day);
      final nextStart = isExactMidnight ? baseUtc : baseUtc.add(const Duration(days: 1));
      final nextEnd = DateTime.utc(nextStart.year, nextStart.month + 1, nextStart.day);
      final billedAcct = await billingRepo.createInvoice(
        accountId,
        equipmentFee: 2,
        periodStart: _fmtIsoDate(nextStart),
        periodEnd: _fmtIsoDate(nextEnd),
      );
      expect(billedAcct.isPayable, isTrue);
      expect(billedAcct.currentDue, greaterThan(billedAcct1.currentDue));

      // Full-balance-only billing rejects partial payment with HTTP 400.
      final halfPay = ((billedAcct.currentDue / 2) * 100).round() / 100.0;
      await expectLater(
        () => billingRepo.recordBillingPayment(
          accountId,
          invoiceId: billedAcct.latestInvoiceId,
          amount: halfPay,
          method: 'BankTransfer',
          reference: 'BIL-PARTIAL-${DateTime.now().millisecondsSinceEpoch}',
          note: 'Partial payment must be rejected',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      final afterBillingPay = await billingRepo.recordBillingPayment(
        accountId,
        invoiceId: billedAcct.latestInvoiceId,
        amount: billedAcct.currentDue,
        method: 'BankTransfer',
        reference: 'BIL-${DateTime.now().millisecondsSinceEpoch}',
        note: 'Billing office full bank transfer test',
      );
      expect(afterBillingPay.currentDue, 0.0);
      expect(afterBillingPay.invoiceStatus, 'Paid');

      // 3rd cycle invoice paid in full via Retail counter ('BankTransfer').
      final cycle3Start = nextEnd.add(const Duration(days: 1));
      final cycle3End =
          DateTime.utc(cycle3Start.year, cycle3Start.month + 1, cycle3Start.day);
      final billedAcct3 = await billingRepo.createInvoice(
        accountId,
        equipmentFee: 3,
        periodStart: _fmtIsoDate(cycle3Start),
        periodEnd: _fmtIsoDate(cycle3End),
      );
      expect(billedAcct3.isPayable, isTrue);

      final afterRetailPay = await retailRepo.recordRetailPayment(
        accountId,
        invoiceId: billedAcct3.latestInvoiceId,
        amount: billedAcct3.currentDue,
        method: 'BankTransfer',
        reference: 'RET-${DateTime.now().millisecondsSinceEpoch}',
        note: 'Retail counter full bank transfer test',
      );
      expect(afterRetailPay.currentDue, 0.0);
      expect(afterRetailPay.invoiceStatus, 'Paid');

      // Retail calling collectDeposit must be rejected with HTTP 403 Forbidden (HardeningAndAuditSafety)
      await expectLater(
        () => retailRepo.collectDeposit(
          dialCode,
          amount: 10,
          method: 'Cash',
          reference: 'RET-403-TEST',
          note: 'Should be blocked for Retail',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Retail createCustomer + updateCustomer check
      final suffix = DateTime.now().millisecondsSinceEpoch % 10000000;
      final phone = '+8490$suffix'.padRight(11, '0').substring(0, 11);
      final newCust = await retailRepo.createCustomer(
        name: 'Smoke Test Customer $suffix',
        phone: phone,
        address: '101 Le Loi, Hanoi',
        cityCode: publicCities.first.code,
        customerType: 'Individual',
      );
      expect(newCust.id, greaterThan(0));

      // Duplicate phone on Individual customer must be rejected with HTTP 409 Conflict.
      await expectLater(
        () => retailRepo.createCustomer(
          name: 'Duplicate Individual $suffix',
          phone: phone,
          address: '102 Le Loi, Hanoi',
          cityCode: publicCities.first.code,
          customerType: 'Individual',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      final updatedCust = await retailRepo.updateCustomer(
        newCust.id,
        name: 'Smoke Test Corporate $suffix',
        phone: phone,
        address: '202 Hai Ba Trung, Hanoi',
        cityCode: publicCities.first.code,
        customerType: 'Corporate',
        contactPerson: 'Nguyen Van A',
        taxId: '0101234567',
        status: 'ACTIVE',
      );
      expect(updatedCust.name, 'Smoke Test Corporate $suffix');
      expect(updatedCust.customerType, 'Corporate');

      // --- Part D: Customer depositHeld check, Admin full read-only audit & PermanentlyInactive createInvoice 409 ---
      final custWorkflow =
          await customerRepo.getCustomerOrderWorkflow(orderCode);
      expect(custWorkflow.status, 'Connected');
      expect(custWorkflow.accountId, accountId);

      final custBilling = await customerRepo.listCustomerBilling();
      final activeAcct = custBilling.firstWhere((b) => b.accountId == accountId);
      expect(activeAcct.depositHeld, greaterThan(0));

      // Customer feedback sets OrderModel.hasFeedback == true (no /public/track or /customer/requests calls).
      final submittedFeedback = await customerRepo.submitCustomerOrderFeedback(
        orderCode,
        rating: 5,
        comment: 'Smooth 2-line fiber setup and fast activation.',
      );
      expect(submittedFeedback.rating, 5);
      final custOrdersAfterFb = await customerRepo.listCustomerOrders();
      final ratedOrder =
          custOrdersAfterFb.firstWhere((o) => o.code == orderCode);
      expect(ratedOrder.hasFeedback, isTrue);

      final overdueConns = await leadRepo.listConnections(overdueOnly: true);
      expect(overdueConns, isA<List<ConnectionModel>>());

      final searchedConns = await leadRepo.listConnections(query: orderCode);
      expect(searchedConns.any((c) => c.accountId == accountId), isTrue);

      // Admin read-only checks (verifies GET /orders/search -> 200 OK & bulk connectionCount > 1)
      final adminOrders = await adminRepo.listOrders();
      final adminConns = await adminRepo.listConnections();
      final adminStock = await adminRepo.listEquipmentStock();
      final adminDemand = await adminRepo.listEquipmentDemand();
      final adminDeposits = await adminRepo.listDeposits();
      final adminPlanChanges = await adminRepo.listPlanChanges();
      final adminPlans = await adminRepo.listPlans();
      final adminCustomers = await adminRepo.listCustomers();
      final adminEmployees = await adminRepo.listEmployees();

      expect(adminOrders.any((o) => o.code == orderCode), isTrue);
      final activatedAdminConn =
          adminConns.firstWhere((c) => c.accountId == accountId);
      expect(activatedAdminConn.connectionCount, 2);
      expect(adminStock, isNotEmpty);
      expect(adminDemand, isNotEmpty);
      expect(adminDeposits, isNotEmpty);
      expect(adminPlanChanges, isA<List<PlanChangeRequestModel>>());
      expect(adminPlans, isNotEmpty);
      expect(adminCustomers, isNotEmpty);
      expect(adminEmployees, isNotEmpty);

      // Billing createInvoice on a PermanentlyInactive connection must fail with HTTP 409 Conflict
      final terminatedConn =
          adminConns.firstWhere((c) => c.status == 'PermanentlyInactive');
      await expectLater(
        () => billingRepo.createInvoice(terminatedConn.accountId),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );

      // --- Part E: Walk-in order without requested hardware -> Survey & Install with no hardware ---
      final noHwOrder = await retailRepo.createWalkInOrder(
        customerId: custProfile.id,
        planId: broadbandPlan.id,
        hasNexusLandline: true,
        connectionCount: 1,
        requestedProductId: null,
      );
      final noHwCode = noHwOrder.code;
      final noHwWf0 = await retailRepo.getOrderWorkflow(noHwCode);
      final noHwDeposit =
          (noHwWf0.depositRequired - noHwWf0.depositCollected)
              .clamp(0.0, double.infinity);
      await retailRepo.submitInitialPayment(
        noHwCode,
        amount: noHwDeposit,
        method: noHwDeposit > 0 ? 'Cash' : 'Waiver',
        reference: 'DEP-$noHwCode',
        note: 'No-hardware clearing test',
      );
      await billingRepo.confirmInitialPayment(noHwCode);

      final clearedSurvey = await techRepo.submitSurveyReport(
        noHwCode,
        distanceMeters: 20,
        distanceOk: true,
        serverAvailable: true,
        recommendedProductId: null,
        proposedEquipmentFee: 0,
        proposedInstallationFee: 0,
        siteNotes: 'Customer already owns compatible hardware.',
      );
      expect(clearedSurvey.status, 'SurveySubmitted');
      expect(clearedSurvey.latestSurvey?.recommendedProductId, isNull);

      final approvedNoHw = await leadRepo.reviewSurveyReport(
        noHwCode,
        decision: 'Approved',
        approvedEquipmentFee: 0,
        approvedInstallationFee: 0,
        reviewNote: 'Approved without hardware',
      );
      expect(approvedNoHw.status, 'PendingFinalBilling');
      expect(approvedNoHw.additionalChargeRemaining, 0);

      final readyNoHw = await billingRepo.confirmFinalPayment(noHwCode);
      expect(readyNoHw.status, 'ReadyForInstallation');

      final installedNoHw = await techRepo.submitInstallationReport(
        noHwCode,
        assignedProductId: null,
        equipmentQuantity: null,
        signalTestPassed: true,
        measuredSpeedKbps: 2048,
        customerRepresentative: 'Tran Minh B',
        customerAccepted: true,
        handoverNote: 'Activated on customer CPE',
      );
      expect(installedNoHw.status, 'InstallationSubmitted');
      expect(installedNoHw.latestInstallation?.assignedProductId, isNull);

      final connectedNoHw = await leadRepo.reviewInstallationReport(
        noHwCode,
        decision: 'Approved',
        reviewNote: 'Activated without equipment allocation',
      );
      expect(connectedNoHw.status, 'Connected');
      expect(connectedNoHw.accountId, isNotNull);
      expect(connectedNoHw.accountId!, hasLength(16));

      // --- Part F: Persisted Role Notifications & Real-Time SSE (/api/notifications*) ---
      final custFeed = await customerRepo.listNotifications(limit: 50);
      expect(custFeed.items, isNotEmpty);
      expect(custFeed.items.every((n) => n.role == 'Customer'), isTrue);
      expect(custFeed.unreadCount, greaterThan(0));

      final billingFeedBefore = await billingRepo.listNotifications(limit: 50);
      expect(billingFeedBefore.items, isNotEmpty);
      expect(billingFeedBefore.unreadCount, greaterThan(0));
      final firstBillingNoti =
          billingFeedBefore.items.firstWhere((n) => !n.isRead);
      await billingRepo.markNotificationRead(firstBillingNoti.id);
      final billingFeedAfterOne = await billingRepo.listNotifications(limit: 50);
      expect(
        billingFeedAfterOne.unreadCount,
        billingFeedBefore.unreadCount - 1,
      );
      await billingRepo.markAllNotificationsRead();
      final billingFeedAfterAll = await billingRepo.listNotifications(limit: 50);
      expect(billingFeedAfterAll.unreadCount, 0);

      // Verify live SSE delivery on Billing when Retail submits a deposit
      final sseCancel = CancelToken();
      final sseOpened = Completer<void>();
      final sseReceived = Completer<RoleNotificationModel>();
      final sseReq = await retailRepo.createRequest(
        customerId: custProfile.id,
        planId: broadbandPlan.id,
        hasNexusLandline: true,
        connectionCount: 1,
      );
      final sseOrder = await retailRepo.confirmRequest(sseReq.id);
      final sseSub = billingRepo
          .openNotificationStream(
            cancelToken: sseCancel,
            onOpen: () {
              if (!sseOpened.isCompleted) sseOpened.complete();
            },
          )
          .listen((item) {
            if (item.orderCode == sseOrder.code && !sseReceived.isCompleted) {
              sseReceived.complete(item);
            }
          });
      try {
        await sseOpened.future.timeout(const Duration(seconds: 5));
        final sseWf = await retailRepo.getOrderWorkflow(sseOrder.code);
        final sseDeposit =
            (sseWf.depositRequired - sseWf.depositCollected)
                .clamp(0.0, double.infinity);
        await retailRepo.submitInitialPayment(
          sseOrder.code,
          amount: sseDeposit,
          method: sseDeposit > 0 ? 'Cash' : 'Waiver',
          reference: 'DEP-${sseOrder.code}',
          note: 'Live SSE delivery smoke check',
        );
        final streamed =
            await sseReceived.future.timeout(const Duration(seconds: 5));
        expect(streamed.role, 'Billing');
        expect(streamed.orderCode, sseOrder.code);
        expect(streamed.route, '/billing/confirmations');
        expect(streamed.isRead, isFalse);
      } finally {
        sseCancel.cancel('smoke test complete');
        await sseSub.cancel();
      }

      // --- Part G: Per-User FCM Push Token Lifecycle (/api/push-tokens) ---
      const smokePushToken = 'fcm-smoke-device-token-2026-0001';
      await customerRepo.registerPushToken(smokePushToken, platform: 'android');
      // Duplicate idempotent upsert
      await customerRepo.registerPushToken(smokePushToken, platform: 'android');
      // Shared-device reassignment to Billing strips Customer ownership
      await billingRepo.registerPushToken(smokePushToken, platform: 'android');
      // Prior user's unregister is a safe no-op and does not strip Billing's token
      await customerRepo.unregisterPushToken(smokePushToken);
      // Current owner cleanly removes the token
      await billingRepo.unregisterPushToken(smokePushToken);
      // Invalid short token fails with HTTP 400 ProblemDetails
      await expectLater(
        () => customerRepo.registerPushToken('bad'),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 400),
        ),
      );

      // --- Part H: Customer Portal Provisioning, Self-Service Password Change, Reset Policy & SecurityStamp ---
      final portalSuffix = (DateTime.now().millisecondsSinceEpoch % 1000000) + 1;
      final phoneWithLogin =
          '+8491$portalSuffix'.padRight(11, '1').substring(0, 11);
      final createdWithLogin = await retailRepo.createCustomer(
        name: 'Nguyễn Minh Khôi $portalSuffix',
        phone: phoneWithLogin,
        address: '15 Trang Tien, Hanoi',
        cityCode: publicCities.first.code,
        customerType: 'Individual',
        createPortalLogin: true,
      );
      expect(createdWithLogin.id, greaterThan(0));
      expect(createdWithLogin.portalUsername, isNotNull);
      expect(createdWithLogin.portalUsername, isNotEmpty);
      expect(createdWithLogin.temporaryPassword, isNotNull);
      expect(createdWithLogin.temporaryPassword!.length, 14);
      expect(createdWithLogin.portalPasswordChangedByUser, isFalse);

      // Subsequent GET /customers returns portalUsername but never exposes temporaryPassword.
      final listedWithLogin =
          await retailRepo.listCustomers(query: createdWithLogin.code);
      final fetchedWithLogin =
          listedWithLogin.firstWhere((c) => c.id == createdWithLogin.id);
      expect(fetchedWithLogin.portalUsername, createdWithLogin.portalUsername);
      expect(fetchedWithLogin.temporaryPassword, isNull);
      expect(fetchedWithLogin.portalPasswordChangedByUser, isFalse);

      // Create customer without login, then provision via POST /customers/{id}/portal-login.
      final phoneWithoutLogin =
          '+8492$portalSuffix'.padRight(11, '2').substring(0, 11);
      final createdWithoutLogin = await retailRepo.createCustomer(
        name: 'Portal Provision Customer $portalSuffix',
        phone: phoneWithoutLogin,
        address: '22 Ly Thuong Kiet, Hanoi',
        cityCode: publicCities.first.code,
        customerType: 'Individual',
        createPortalLogin: false,
      );
      expect(createdWithoutLogin.portalUsername, isNull);
      expect(createdWithoutLogin.temporaryPassword, isNull);

      final provisioned = await retailRepo
          .provisionCustomerPortalLogin(createdWithoutLogin.id);
      expect(provisioned.customerId, createdWithoutLogin.id);
      expect(provisioned.customerCode, createdWithoutLogin.code);
      expect(provisioned.username, isNotEmpty);
      expect(provisioned.temporaryPassword.length, 14);

      // Retail reset password succeeds while portalPasswordChangedByUser == false.
      final retailReset = await retailRepo
          .resetCustomerPortalPassword(createdWithoutLogin.id);
      expect(retailReset.customerId, createdWithoutLogin.id);
      expect(retailReset.username, provisioned.username);
      expect(retailReset.temporaryPassword.length, 14);
      expect(
        retailReset.temporaryPassword,
        isNot(provisioned.temporaryPassword),
      );

      // Customer signs in with temp password and changes it via POST /customer/password.
      final portalCustomerRepo = _newRepo();
      final portalLoginSession = await portalCustomerRepo.login(
        retailReset.username,
        retailReset.temporaryPassword,
      );
      expect(portalLoginSession.isAuthenticated, isTrue);
      expect(portalLoginSession.nexusRole, NexusRole.customer);
      expect(portalLoginSession.customerId, createdWithoutLogin.id);

      const customPassword = 'Customer-Own-Password-2026!';
      await portalCustomerRepo.changeCustomerPassword(
        currentPassword: retailReset.temporaryPassword,
        newPassword: customPassword,
      );

      // Rotated cookie + refreshed CSRF remain valid for the active device.
      final refreshedPortalSession = await portalCustomerRepo.fetchSession();
      expect(refreshedPortalSession.isAuthenticated, isTrue);
      final portalProfile = await portalCustomerRepo.getCustomerProfile();
      expect(portalProfile.id, createdWithoutLogin.id);
      await portalCustomerRepo.registerPushToken(
        'fcm-smoke-portal-customer-2026-0001',
        platform: 'android',
      );

      // Retail reset now fails with HTTP 403 once customer has set their own password.
      final afterSelfChangeList =
          await retailRepo.listCustomers(query: createdWithoutLogin.code);
      final afterSelfChangeCust =
          afterSelfChangeList.firstWhere((c) => c.id == createdWithoutLogin.id);
      expect(afterSelfChangeCust.portalPasswordChangedByUser, isTrue);
      expect(afterSelfChangeCust.temporaryPassword, isNull);

      await expectLater(
        () => retailRepo.resetCustomerPortalPassword(createdWithoutLogin.id),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Admin reset succeeds, flips flag back to false, and invalidates old customer cookie (401 SecurityStamp).
      final adminReset = await adminRepo
          .resetCustomerPortalPassword(createdWithoutLogin.id);
      expect(adminReset.customerId, createdWithoutLogin.id);
      expect(adminReset.username, provisioned.username);
      expect(adminReset.temporaryPassword.length, 14);
      expect(adminReset.temporaryPassword, isNot(customPassword));

      await expectLater(
        () => portalCustomerRepo.getCustomerProfile(),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );

      final afterAdminResetList =
          await adminRepo.listCustomers(query: createdWithoutLogin.code);
      final afterAdminResetCust =
          afterAdminResetList.firstWhere((c) => c.id == createdWithoutLogin.id);
      expect(afterAdminResetCust.portalPasswordChangedByUser, isFalse);
      expect(afterAdminResetCust.temporaryPassword, isNull);

      final reloginRepo = _newRepo();
      final reloginSession = await reloginRepo.login(
        adminReset.username,
        adminReset.temporaryPassword,
      );
      expect(reloginSession.isAuthenticated, isTrue);
      expect(reloginSession.customerId, createdWithoutLogin.id);
      await reloginRepo.logout();

      // --- Part I: Connection Lifecycle RBAC (TechLead-only direct actions) & Lifecycle Requests (/api/lifecycle-requests*) ---
      final activeConn = (await techRepo.listConnections(query: orderCode))
          .firstWhere((c) => c.accountId == accountId);
      expect(activeConn.id, isNotNull);
      final connId = activeConn.id!;

      // Technical direct suspend must be rejected with HTTP 403 Forbidden.
      await expectLater(
        () => techRepo.suspendConnection(
          accountId,
          reason: 'Direct technical attempt should fail',
        ),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 403),
        ),
      );

      // Technical submits Suspend request -> Admin rejects -> connection stays Active.
      final lifecycleReq1 = await techRepo.submitLifecycleRequest(
        connectionId: connId,
        action: 'Suspend',
        reason: 'Scheduled splice maintenance',
      );
      expect(lifecycleReq1.status, 'Pending');
      expect(lifecycleReq1.action, 'Suspend');

      final pendingLifecycle = await leadRepo.listLifecycleRequests(
        status: 'Pending',
        connectionId: connId,
      );
      expect(pendingLifecycle.any((r) => r.id == lifecycleReq1.id), isTrue);

      final rejectedLifecycle = await adminRepo.rejectLifecycleRequest(
        lifecycleReq1.id,
        note: 'Defer until weekend window',
      );
      expect(rejectedLifecycle.status, 'Rejected');

      // Technical submits Suspend request -> TechLead approves -> connection becomes TemporarilyInactive.
      final lifecycleReq2 = await techRepo.submitLifecycleRequest(
        connectionId: connId,
        action: 'Suspend',
        reason: 'Approved weekend maintenance window',
      );
      final approvedLifecycle = await leadRepo.approveLifecycleRequest(
        lifecycleReq2.id,
        note: 'Approved by TechLead',
      );
      expect(approvedLifecycle.status, 'Approved');
      expect(approvedLifecycle.currentConnectionStatus, 'TemporarilyInactive');

      // Technical submits Reactivate request -> TechLead directly reactivates -> pending request auto-resolves as Approved.
      final lifecycleReq3 = await techRepo.submitLifecycleRequest(
        connectionId: connId,
        action: 'Reactivate',
        reason: 'Maintenance finished',
      );
      final reactivatedConn = await leadRepo.reactivateConnection(accountId);
      expect(reactivatedConn.status, 'Active');
      final allLifecycleForConn =
          await leadRepo.listLifecycleRequests(connectionId: connId);
      final autoResolved =
          allLifecycleForConn.firstWhere((r) => r.id == lifecycleReq3.id);
      expect(autoResolved.status, 'Approved');

      // --- Part J: Staff Self-Service Profile & Password (/api/me, PUT /me, POST /me/password + rotated cookie & SecurityStamp) ---
      final retailProfile = await retailRepo.getStaffProfile();
      expect(retailProfile.username, 'retail.demo');
      expect(retailProfile.role, 'Retail');

      final techProfileBefore = await techRepo.getStaffProfile();
      expect(techProfileBefore.username, 'technical.demo');
      expect(techProfileBefore.role, 'Technical');
      expect(techProfileBefore.active, isTrue);

      final renamedTech = await techRepo.updateStaffProfile(
        displayName: 'Field Ops Smoke Updated',
      );
      expect(renamedTech.displayName, 'Field Ops Smoke Updated');
      final renamedSession = await techRepo.fetchSession();
      expect(renamedSession.displayName, 'Field Ops Smoke Updated');
      await techRepo.updateStaffProfile(
        displayName: techProfileBefore.displayName,
      );

      // Second device session is invalidated (401 SecurityStamp) while active device keeps rotated cookie.
      final techOtherDevice = _newRepo();
      await techOtherDevice.login('technical.demo', 'Nexus-Demo-2026!');
      const rotatedStaffPass = 'Staff-Rotated-Pass-2026!';
      await techRepo.changeStaffPassword(
        currentPassword: 'Nexus-Demo-2026!',
        newPassword: rotatedStaffPass,
      );

      final rotatedTechSession = await techRepo.fetchSession();
      expect(rotatedTechSession.isAuthenticated, isTrue);
      final afterRotateProfile = await techRepo.getStaffProfile();
      expect(afterRotateProfile.username, 'technical.demo');

      await expectLater(
        () => techOtherDevice.getStaffProfile(),
        throwsA(
          isA<NexusApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );

      // Restore demo staff password cleanly.
      await techRepo.changeStaffPassword(
        currentPassword: rotatedStaffPass,
        newPassword: 'Nexus-Demo-2026!',
      );
      expect((await techRepo.fetchSession()).isAuthenticated, isTrue);

      await Future.wait([
        customerRepo.logout(),
        retailRepo.logout(),
        billingRepo.logout(),
        techRepo.logout(),
        leadRepo.logout(),
        adminRepo.logout(),
      ]);
    },
    skip: kRunLiveSmoke
        ? false
        : 'Skipped offline (pass --dart-define=RUN_LIVE_SMOKE=true to run against backend).',
  );
}
