import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Application role presets matching backend roles plus Public landing.
enum NexusRole {
  public(
    label: 'Public',
    shortLabel: 'Public',
    demoUsername: 'guest',
    displayName: 'Guest Visitor',
    subtitle: 'Sign In',
    defaultRoute: '/auth/login',
    accent: NexusColors.publicAccent,
  ),
  customer(
    label: 'Customer',
    shortLabel: 'Customer',
    demoUsername: 'customer.demo',
    displayName: 'Tran Minh B',
    subtitle: 'Orders & Billing',
    defaultRoute: '/customer/overview',
    accent: NexusColors.customerAccent,
  ),
  retail(
    label: 'Retail',
    shortLabel: 'Retail',
    demoUsername: 'retail.demo',
    displayName: 'Retail Outlet #101',
    subtitle: 'Intake, Orders & Counter Pay',
    defaultRoute: '/retail/customers',
    accent: NexusColors.retailAccent,
  ),
  technical(
    label: 'Technical',
    shortLabel: 'Technical',
    demoUsername: 'technical.demo',
    displayName: 'Field Ops Engineer',
    subtitle: 'Site Survey, Install & Lifecycle',
    defaultRoute: '/technical/survey',
    accent: NexusColors.technicalAccent,
  ),
  techLead(
    label: 'Tech-Lead',
    shortLabel: 'TechLead',
    demoUsername: 'techlead.demo',
    displayName: 'TechLead Demo',
    subtitle: 'Approvals, Activation & Lines',
    defaultRoute: '/techlead/review',
    accent: NexusColors.techLeadAccent,
  ),
  billing(
    label: 'Billing',
    shortLabel: 'Billing',
    demoUsername: 'billing.demo',
    displayName: 'Accounts Officer',
    subtitle: 'Invoices 12.24% & Deposits',
    defaultRoute: '/billing/accounts',
    accent: NexusColors.billingAccent,
  ),
  admin(
    label: 'Admin',
    shortLabel: 'Admin',
    demoUsername: 'admin.demo',
    displayName: 'Operations Lead',
    subtitle: 'Executive Overview & Inventory',
    defaultRoute: '/admin/overview',
    accent: NexusColors.adminAccent,
  );

  const NexusRole({
    required this.label,
    required this.shortLabel,
    required this.demoUsername,
    required this.displayName,
    required this.subtitle,
    required this.defaultRoute,
    required this.accent,
  });

  final String label;
  final String shortLabel;
  final String demoUsername;
  final String displayName;
  final String subtitle;
  final String defaultRoute;
  final Color accent;
}

/// Core service categories in Nexus Service Marketing System.
enum ServiceType {
  broadband('B', 'Broadband', 500.0),
  dialUp('D', 'Dial-Up', 325.0),
  landline('T', 'Landline', 250.0);

  const ServiceType(this.code, this.label, this.standardDeposit);

  final String code;
  final String label;
  final double standardDeposit;

  static ServiceType fromApi(String raw) {
    final normalized = raw.trim().toUpperCase();
    return switch (normalized) {
      'B' || 'BROADBAND' => ServiceType.broadband,
      'D' || 'DIAL_UP' || 'DIAL-UP' || 'DIALUP' => ServiceType.dialUp,
      'T' || 'LANDLINE' || 'TELEPHONE' => ServiceType.landline,
      _ => ServiceType.broadband,
    };
  }
}

class CityModel {
  const CityModel({required this.code, required this.name});

  final String code;
  final String name;
}

class ServicePlanModel {
  const ServicePlanModel({
    required this.id,
    required this.name,
    required this.type,
    required this.description,
    required this.price,
    required this.validityMonths,
    this.speedKbps,
    this.hoursAllowance,
    this.localCallRate = 0,
    this.stdCallRate = 0,
    this.mobileMsgRate = 0,
    this.active = true,
  });

  final int id;
  final String name;
  final ServiceType type;
  final String description;
  final double price;
  final int validityMonths;
  final int? speedKbps;
  final int? hoursAllowance;
  final double localCallRate;
  final double stdCallRate;
  final double mobileMsgRate;
  final bool active;

  String get validityLabel => switch (validityMonths) {
    1 => 'Monthly',
    3 => 'Quarterly',
    6 => 'Half-Yearly',
    12 => 'Yearly',
    _ => 'Per Cycle',
  };
}

class CustomerModel {
  const CustomerModel({
    required this.id,
    required this.code,
    required this.name,
    required this.phone,
    required this.address,
    required this.cityCode,
    required this.email,
    required this.customerType,
    required this.status,
    this.taxId,
    this.contactPerson,
    this.portalUsername,
    this.portalPasswordChangedByUser = false,
    this.temporaryPassword,
  });

  final int id;
  final String code;
  final String name;
  final String phone;
  final String address;
  final String cityCode;
  final String email;
  final String customerType;
  final String status; // ACTIVE | SUSPENDED
  final String? taxId;
  final String? contactPerson;
  final String? portalUsername;
  final bool portalPasswordChangedByUser;
  final String? temporaryPassword;
}

class ServiceRequestModel {
  const ServiceRequestModel({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.planId,
    required this.planName,
    required this.type,
    required this.cityCode,
    required this.address,
    required this.hasNexusLandline,
    required this.price,
    required this.connectionCount,
    required this.createdAt,
    this.requestedProductId,
    this.requestedProductName,
  });

  final int id;
  final int customerId;
  final String customerName;
  final String customerPhone;
  final int planId;
  final String planName;
  final ServiceType type;
  final String cityCode;
  final String address;
  final bool hasNexusLandline;
  final double price;
  final int connectionCount;
  final String createdAt;
  final int? requestedProductId;
  final String? requestedProductName;
}

class OrderTimelineEntry {
  const OrderTimelineEntry({
    required this.status,
    required this.at,
    required this.actor,
    required this.note,
    this.distanceOk,
    this.serverAvailable,
    this.landlineFeasible,
  });

  final String status;
  final String at;
  final String actor;
  final String note;
  final bool? distanceOk;
  final bool? serverAvailable;
  final bool? landlineFeasible;
}

class OrderModel {
  const OrderModel({
    required this.code,
    required this.requestId,
    required this.status, // Pending | PendingInitialBilling | SurveyPending | SurveySubmitted | PendingFinalBilling | ReadyForInstallation | InstallationSubmitted | Connected | NotFeasible | Cancelled
    required this.customerName,
    required this.customerCode,
    required this.customerPhone,
    required this.cityCode,
    required this.address,
    required this.planName,
    required this.type,
    required this.connectionCount,
    required this.snapshotPrice,
    required this.hasNexusLandline,
    required this.createdAt,
    required this.depositStatus,
    required this.depositCollected,
    required this.depositRequired,
    required this.bulkDiscountPercent,
    required this.timeline,
    this.accountId,
    this.activatedAt,
    this.assignedProductName,
    this.feedbackRating,
    this.feedbackComment,
    this.assignedProductId,
    this.additionalChargeTotal = 0,
    this.additionalChargePaid = 0,
    this.hasPendingStage2Payment = false,
    this.hasFeedback = false,
    this.requestedProductId,
    this.requestedProductName,
  });

  final String code;
  final int requestId;
  final String status;
  final String customerName;
  final String customerCode;
  final String customerPhone;
  final String cityCode;
  final String address;
  final String planName;
  final ServiceType type;
  final int connectionCount;
  final double snapshotPrice;
  final bool hasNexusLandline;
  final String createdAt;
  final String depositStatus;
  final double depositCollected;
  final double depositRequired;
  final int bulkDiscountPercent;
  final List<OrderTimelineEntry> timeline;
  final String? accountId;
  final String? activatedAt;
  final String? assignedProductName;
  final int? feedbackRating;
  final String? feedbackComment;
  final int? assignedProductId;
  final double additionalChargeTotal;
  final double additionalChargePaid;
  final bool hasPendingStage2Payment;
  final bool hasFeedback;
  final int? requestedProductId;
  final String? requestedProductName;

  OrderModel copyWith({
    String? status,
    String? customerName,
    String? customerPhone,
    String? depositStatus,
    double? depositCollected,
    List<OrderTimelineEntry>? timeline,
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
    int? requestedProductId,
    String? requestedProductName,
  }) =>
      OrderModel(
        code: code,
        requestId: requestId,
        status: status ?? this.status,
        customerName: customerName ?? this.customerName,
        customerCode: customerCode,
        customerPhone: customerPhone ?? this.customerPhone,
        cityCode: cityCode,
        address: address,
        planName: planName,
        type: type,
        connectionCount: connectionCount,
        snapshotPrice: snapshotPrice,
        hasNexusLandline: hasNexusLandline,
        createdAt: createdAt,
        depositStatus: depositStatus ?? this.depositStatus,
        depositCollected: depositCollected ?? this.depositCollected,
        depositRequired: depositRequired,
        bulkDiscountPercent: bulkDiscountPercent,
        timeline: timeline ?? this.timeline,
        accountId: accountId ?? this.accountId,
        activatedAt: activatedAt ?? this.activatedAt,
        assignedProductId: assignedProductId ?? this.assignedProductId,
        assignedProductName: assignedProductName ?? this.assignedProductName,
        feedbackRating: feedbackRating ?? this.feedbackRating,
        feedbackComment: feedbackComment ?? this.feedbackComment,
        additionalChargeTotal:
            additionalChargeTotal ?? this.additionalChargeTotal,
        additionalChargePaid: additionalChargePaid ?? this.additionalChargePaid,
        hasPendingStage2Payment:
            hasPendingStage2Payment ?? this.hasPendingStage2Payment,
        hasFeedback: hasFeedback ?? this.hasFeedback,
        requestedProductId: requestedProductId ?? this.requestedProductId,
        requestedProductName: requestedProductName ?? this.requestedProductName,
      );
}

class ConnectionModel {
  const ConnectionModel({
    required this.accountId,
    required this.orderCode,
    required this.customerName,
    required this.customerPhone,
    required this.cityCode,
    required this.planName,
    required this.type,
    required this.status, // Active | TemporarilyInactive | PermanentlyInactive
    required this.activatedAt,
    required this.equipmentName,
    required this.connectionCount,
    required this.depositHeld,
    required this.refundStatus,
    this.id,
    this.suspendReason,
    this.suspendedAt,
    this.terminatedAt,
    this.isOverdue = false,
    this.overdueAmount = 0,
  });

  final String accountId;
  final String orderCode;
  final String customerName;
  final String customerPhone;
  final String cityCode;
  final String planName;
  final ServiceType type;
  final String status;
  final String activatedAt;
  final String equipmentName;
  final int connectionCount;
  final double depositHeld;
  final String refundStatus;
  final int? id;
  final String? suspendReason;
  final String? suspendedAt;
  final String? terminatedAt;
  final bool isOverdue;
  final double overdueAmount;
}

class EquipmentModel {
  const EquipmentModel({
    required this.id,
    required this.name,
    required this.description,
    required this.quantityInStock,
    required this.replacementPrice,
    required this.allocatedCount,
    required this.serviceType,
    this.active = true,
    this.pendingAllocations = 0,
  });

  final int id;
  final String name;
  final String description;
  final int quantityInStock;
  final double replacementPrice;
  final int allocatedCount;
  final ServiceType serviceType;
  final bool active;
  final int pendingAllocations;

  bool get isLowStock => quantityInStock < 10;
}

class InvoiceModel {
  const InvoiceModel({
    required this.id,
    required this.invoiceNumber,
    required this.periodLabel,
    required this.rentalAmount,
    required this.callUsageAmount,
    required this.equipmentFee,
    required this.taxAmount,
    required this.previousDueBalance,
    required this.totalAmount,
    required this.paidAmount,
    required this.dueAmount,
    required this.status, // Unpaid | Paid | RolledOver
    this.billingPeriodEndIso,
    this.paidAt,
    this.dueDate,
    this.discountAmount = 0,
    this.discountPercent = 0,
    this.localMinutes = 0,
    this.stdMinutes = 0,
    this.mobileMinutes = 0,
  });

  final int id;
  final String invoiceNumber;
  final String periodLabel;
  final double rentalAmount;
  final double callUsageAmount;
  final double equipmentFee;
  final double taxAmount;
  final double previousDueBalance;
  final double totalAmount;
  final double paidAmount;
  final double dueAmount;
  final String status;
  final String? billingPeriodEndIso;
  final String? paidAt;
  final String? dueDate;
  final double discountAmount;
  final int discountPercent;
  final int localMinutes;
  final int stdMinutes;
  final int mobileMinutes;
}

class PaymentRecordModel {
  const PaymentRecordModel({
    required this.receiptCode,
    required this.invoiceNumber,
    required this.amount,
    required this.paidAt,
    required this.channel, // CustomerPortal | RetailOutlet | CityOffice
    required this.actor,
    required this.note,
    this.id,
    this.method = 'Cash',
    this.reference,
    this.isReversed = false,
    this.reversalReason,
  });

  final String receiptCode;
  final String invoiceNumber;
  final double amount;
  final String paidAt;
  final String channel;
  final String actor;
  final String note;
  final int? id;
  final String method;
  final String? reference;
  final bool isReversed;
  final String? reversalReason;
}

DateTime? _parseUtcDateTimestamp(String? raw) {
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

class BillingAccountModel {
  const BillingAccountModel({
    required this.accountId,
    required this.orderCode,
    required this.customerName,
    required this.customerCode,
    required this.planName,
    required this.type,
    required this.cityCode,
    required this.connectionCount,
    required this.connectionStatus,
    required this.invoiceStatus, // NotBilled | Unpaid | Paid
    required this.currentTotal,
    required this.currentPaid,
    required this.currentDue,
    required this.depositHeld,
    required this.refundStatus,
    required this.invoices,
    required this.payments,
    this.latestInvoiceId,
    this.latestInvoiceNumber,
    this.dueDate,
    this.paidAt,
    this.refundAmount = 0,
    this.refundedAt,
    this.localMinutes = 0,
    this.stdMinutes = 0,
    this.mobileMinutes = 0,
    this.discountAmount = 0,
    this.discountPercent = 0,
  });

  final String accountId;
  final String orderCode;
  final String customerName;
  final String customerCode;
  final String planName;
  final ServiceType type;
  final String cityCode;
  final int connectionCount;
  final String connectionStatus;
  final String invoiceStatus;
  final double currentTotal;
  final double currentPaid;
  final double currentDue;
  final double depositHeld;
  final String refundStatus;
  final List<InvoiceModel> invoices;
  final List<PaymentRecordModel> payments;
  final int? latestInvoiceId;
  final String? latestInvoiceNumber;
  final String? dueDate;
  final String? paidAt;
  final double refundAmount;
  final String? refundedAt;
  final int localMinutes;
  final int stdMinutes;
  final int mobileMinutes;
  final double discountAmount;
  final int discountPercent;

  bool get isPayable =>
      invoiceStatus != 'NotBilled' &&
      latestInvoiceId != null &&
      currentDue > 0;

  bool get isOverdue {
    if (!isPayable) return false;
    final parsedDueDate = _parseUtcDateTimestamp(dueDate);
    if (parsedDueDate == null) return false;
    return parsedDueDate.isBefore(DateTime.now().toUtc());
  }

  /// Latest non-reversed payment timestamp, falling back to invoice `paidAt`.
  String? get lastPaymentTimestamp {
    for (final p in payments) {
      if (!p.isReversed && p.paidAt.trim().isNotEmpty && p.paidAt.trim() != '—') {
        return p.paidAt;
      }
    }
    if (paidAt != null && paidAt!.trim().isNotEmpty && paidAt!.trim() != '—') {
      return paidAt;
    }
    if (invoices.isNotEmpty) {
      final invPaid = invoices.first.paidAt;
      if (invPaid != null && invPaid.trim().isNotEmpty && invPaid.trim() != '—') {
        return invPaid;
      }
    }
    return null;
  }

  /// End of the latest billed period (= start of the next billing cycle).
  String? get nextBillingCycleIso {
    if (invoices.isEmpty) return null;
    final endIso = invoices.first.billingPeriodEndIso?.trim();
    if (endIso != null && endIso.isNotEmpty) return endIso;
    return null;
  }

  BillingAccountModel copyWith({
    double? depositHeld,
    double? refundAmount,
    String? refundedAt,
  }) =>
      BillingAccountModel(
        accountId: accountId,
        orderCode: orderCode,
        customerName: customerName,
        customerCode: customerCode,
        planName: planName,
        type: type,
        cityCode: cityCode,
        connectionCount: connectionCount,
        connectionStatus: connectionStatus,
        invoiceStatus: invoiceStatus,
        currentTotal: currentTotal,
        currentPaid: currentPaid,
        currentDue: currentDue,
        depositHeld: depositHeld ?? this.depositHeld,
        refundStatus: refundStatus,
        invoices: invoices,
        payments: payments,
        latestInvoiceId: latestInvoiceId,
        latestInvoiceNumber: latestInvoiceNumber,
        dueDate: dueDate,
        paidAt: paidAt,
        refundAmount: refundAmount ?? this.refundAmount,
        refundedAt: refundedAt ?? this.refundedAt,
        localMinutes: localMinutes,
        stdMinutes: stdMinutes,
        mobileMinutes: mobileMinutes,
        discountAmount: discountAmount,
        discountPercent: discountPercent,
      );

  double get paymentProgress {
    if (currentTotal <= 0) return invoiceStatus == 'NotBilled' ? 0 : 1;
    return (currentPaid / currentTotal).clamp(0.0, 1.0);
  }
}

class DepositTransactionModel {
  const DepositTransactionModel({
    required this.kind,
    required this.amount,
    required this.reference,
    required this.method,
    this.actor,
    required this.at,
    this.note = '',
    this.collectedAfter = 0,
    this.refundedAfter = 0,
    this.retailShopId,
    this.id,
    this.operationId,
    this.sourceInvoiceId,
  });

  final String kind; // Collection | Refund
  final double amount;
  final String reference;
  final String method;
  final String? actor;
  final String at;
  final String note;
  final double collectedAfter;
  final double refundedAfter;
  final int? retailShopId;
  final int? id;
  final String? operationId;
  final int? sourceInvoiceId;
}

class DepositLedgerModel {
  const DepositLedgerModel({
    required this.orderCode,
    required this.accountId,
    required this.customerName,
    required this.type,
    required this.connectionCount,
    required this.orderStatus,
    required this.grossDeposit,
    required this.bulkDiscountPercent,
    required this.requiredAmount,
    required this.collectedAmount,
    required this.refundedAmount,
    required this.status, // Uncollected | PartiallyCollected | Collected | Waived | RefundPending | Refunded | Closed
    required this.lastUpdated,
    this.remainingToCollectOverride,
    this.refundableAmountOverride,
    this.connectionStatus,
    this.transactions = const [],
  });

  final String orderCode;
  final String? accountId;
  final String customerName;
  final ServiceType type;
  final int connectionCount;
  final String orderStatus;
  final double grossDeposit;
  final int bulkDiscountPercent;
  final double requiredAmount;
  final double collectedAmount;
  final double refundedAmount;
  final String status;
  final String lastUpdated;
  final double? remainingToCollectOverride;
  final double? refundableAmountOverride;
  final String? connectionStatus;
  final List<DepositTransactionModel> transactions;

  double get balanceHeld =>
      (collectedAmount - refundedAmount).clamp(0.0, double.infinity);

  double get remainingToCollect {
    final closed = orderStatus == 'Cancelled' ||
        orderStatus == 'NotFeasible' ||
        connectionStatus == 'PermanentlyInactive';
    if (remainingToCollectOverride == null && closed) return 0.0;
    final raw = remainingToCollectOverride ?? (requiredAmount - collectedAmount);
    return raw < 0 ? 0.0 : raw;
  }

  double get refundableAmount {
    final raw = refundableAmountOverride ??
        (status == 'RefundPending' ? balanceHeld : 0.0);
    return raw < 0 ? 0.0 : raw;
  }
}

class PlanChangeRequestModel {
  const PlanChangeRequestModel({
    required this.id,
    required this.accountId,
    required this.customerName,
    required this.currentPlanName,
    required this.targetPlanName,
    required this.type,
    required this.requestedBy,
    required this.requestedAt,
    required this.status, // Pending | Approved | Rejected
    required this.note,
    this.connectionId,
    this.currentPlanId,
    this.currentPlanPrice,
    this.targetPlanId,
    this.targetPlanPrice,
    this.requestedById,
    this.reviewedById,
    this.reviewedByName,
    this.reviewedAt,
  });

  final int id;
  final String accountId;
  final String customerName;
  final String currentPlanName;
  final String targetPlanName;
  final ServiceType type;
  final String requestedBy;
  final String requestedAt;
  final String status;
  final String note;
  final int? connectionId;
  final int? currentPlanId;
  final double? currentPlanPrice;
  final int? targetPlanId;
  final double? targetPlanPrice;
  final int? requestedById;
  final int? reviewedById;
  final String? reviewedByName;
  final String? reviewedAt;
}

class StaffAccountModel {
  const StaffAccountModel({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.shopName,
    required this.active,
    this.retailShopId,
    this.customerId,
  });

  final int id;
  final String username;
  final String displayName;
  final String role;
  final String shopName;
  final bool active;
  final int? retailShopId;
  final int? customerId;
}

/// Formatting & domain calculation helpers matching backend rules.
String formatUsd(double amount) {
  final negative = amount < 0;
  final fixed = amount.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final buffer = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    final reverseIdx = intPart.length - i;
    buffer.write(intPart[i]);
    if (reverseIdx > 1 && reverseIdx % 3 == 1) {
      buffer.write(',');
    }
  }
  return '${negative ? '-' : ''}\$${buffer.toString()}.${parts[1]}';
}

String formatAccountId(String raw) {
  if (raw.length != 16) return raw;
  return '${raw[0]}-${raw.substring(1, 4)}-${raw.substring(4)}';
}

int bulkDepositDiscountPercent(int lines) {
  if (lines >= 51) return 100;
  if (lines >= 25) return 75;
  if (lines >= 15) return 50;
  if (lines >= 10) return 25;
  return 0;
}

/// Static realistic mock dataset aligned with Nexus backend docs/api.md.
abstract final class NexusMockData {
  static const List<CityModel> cities = [
    CityModel(code: '101', name: 'Hanoi'),
    CityModel(code: '102', name: 'Ho Chi Minh City'),
    CityModel(code: '103', name: 'Da Nang'),
    CityModel(code: '104', name: 'Hai Phong'),
  ];

  static const List<ServicePlanModel> plans = [
    ServicePlanModel(
      id: 1,
      name: 'BB Basic',
      type: ServiceType.broadband,
      description: 'Dedicated residential & SME broadband · Unlimited data',
      price: 225.00,
      validityMonths: 1,
      speedKbps: 2048,
    ),
    ServicePlanModel(
      id: 2,
      name: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      description: 'High-speed fiber SLA · Static IPv4 & priority routing',
      price: 620.00,
      validityMonths: 3,
      speedKbps: 8192,
    ),
    ServicePlanModel(
      id: 3,
      name: 'BB Corporate Yearly',
      type: ServiceType.broadband,
      description: 'Enterprise symmetric trunk · 99.95% uptime SLA',
      price: 2400.00,
      validityMonths: 12,
      speedKbps: 20480,
    ),
    ServicePlanModel(
      id: 4,
      name: 'Dial-Up 60 Hours',
      type: ServiceType.dialUp,
      description: '60-hour monthly bundle · Requires Nexus Landline',
      price: 130.00,
      validityMonths: 1,
      hoursAllowance: 60,
    ),
    ServicePlanModel(
      id: 5,
      name: 'Dial-Up Unlimited',
      type: ServiceType.dialUp,
      description: 'Unmetered dial-up access · Quarterly billing cycle',
      price: 360.00,
      validityMonths: 3,
      hoursAllowance: 720,
    ),
    ServicePlanModel(
      id: 6,
      name: 'Landline Local',
      type: ServiceType.landline,
      description: 'Fixed voice line · Unlimited intra-city calls',
      price: 45.00,
      validityMonths: 1,
      localCallRate: 0.02,
      stdCallRate: 0.08,
      mobileMsgRate: 0.05,
    ),
    ServicePlanModel(
      id: 7,
      name: 'Landline STD Monthly',
      type: ServiceType.landline,
      description: 'Voice + STD long-distance · 120 free local mins',
      price: 75.00,
      validityMonths: 1,
      localCallRate: 0.01,
      stdCallRate: 0.05,
      mobileMsgRate: 0.04,
    ),
    ServicePlanModel(
      id: 8,
      name: 'Landline STD Yearly',
      type: ServiceType.landline,
      description: 'Annual business voice trunk · Reduced STD tariffs',
      price: 780.00,
      validityMonths: 12,
      localCallRate: 0.01,
      stdCallRate: 0.04,
      mobileMsgRate: 0.03,
    ),
    ServicePlanModel(
      id: 9,
      name: 'Legacy Copper 512K',
      type: ServiceType.broadband,
      description: 'Archived copper broadband tier · Discontinued',
      price: 120.00,
      validityMonths: 1,
      speedKbps: 512,
      active: false,
    ),
  ];

  static const List<CustomerModel> customers = [
    CustomerModel(
      id: 1,
      code: 'CUS-000001',
      name: 'Tran Minh B',
      phone: '+84912345678',
      address: '28 Nguyen Chi Thanh, Ba Dinh, Hanoi',
      cityCode: '101',
      email: 'tran.minh.b@example.com',
      customerType: 'Corporate',
      status: 'ACTIVE',
      taxId: '0109283746',
      contactPerson: 'Tran Minh B',
      portalUsername: 'customer.demo',
      portalPasswordChangedByUser: true,
    ),
    CustomerModel(
      id: 2,
      code: 'CUS-000002',
      name: 'VietTech Solutions Ltd',
      phone: '+842838221100',
      address: '120 Le Loi, District 1, Ho Chi Minh City',
      cityCode: '102',
      email: 'infra@viettech.vn',
      customerType: 'Enterprise',
      status: 'ACTIVE',
      taxId: '0311223344',
      contactPerson: 'Le Hoang Nam',
      portalUsername: 'viettech.solutions.ltd',
      portalPasswordChangedByUser: false,
    ),
    CustomerModel(
      id: 3,
      code: 'CUS-000003',
      name: 'Nguyen Lan Anh',
      phone: '+84905112233',
      address: '45 Bach Dang, Hai Chau, Da Nang',
      cityCode: '103',
      email: 'lananh.ng@example.com',
      customerType: 'Individual',
      status: 'ACTIVE',
    ),
    CustomerModel(
      id: 4,
      code: 'CUS-000004',
      name: 'Horizon Logistics JSC',
      phone: '+842253889900',
      address: '88 Lach Tray, Ngo Quyen, Hai Phong',
      cityCode: '104',
      email: 'ops@horizonlog.vn',
      customerType: 'Corporate',
      status: 'SUSPENDED',
      taxId: '0208877665',
      contactPerson: 'Pham Quoc Dat',
    ),
  ];

  static const List<ServiceRequestModel> pendingRequests = [
    ServiceRequestModel(
      id: 104,
      customerId: 2,
      customerName: 'VietTech Solutions Ltd',
      customerPhone: '+842838221100',
      planId: 2,
      planName: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      cityCode: '102',
      address: '120 Le Loi, District 1, HCMC',
      hasNexusLandline: false,
      price: 620.00,
      connectionCount: 15,
      createdAt: '2026-12-02 09:15 UTC',
    ),
    ServiceRequestModel(
      id: 105,
      customerId: 3,
      customerName: 'Nguyen Lan Anh',
      customerPhone: '+84905112233',
      planId: 4,
      planName: 'Dial-Up 60 Hours',
      type: ServiceType.dialUp,
      cityCode: '103',
      address: '45 Bach Dang, Hai Chau, Da Nang',
      hasNexusLandline: false,
      price: 130.00,
      connectionCount: 1,
      createdAt: '2026-12-02 10:40 UTC',
    ),
  ];

  static const List<OrderModel> orders = [
    OrderModel(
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
      hasFeedback: true,
      feedbackRating: 5,
      feedbackComment: 'Fast provisioning and stable 10-line corporate throughput.',
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-11-18 08:20 UTC',
          actor: 'retail.demo',
          note: 'Order confirmed at Retail Outlet #101 (10 lines, 25% bulk waiver).',
        ),
        OrderTimelineEntry(
          status: 'Feasible',
          at: '2026-11-19 04:10 UTC',
          actor: 'technical.demo',
          note: 'Distance 0.8km OK · Core port bank #14 available.',
        ),
        OrderTimelineEntry(
          status: 'Connected',
          at: '2026-11-20 14:05 UTC',
          actor: 'technical.demo',
          note: 'Allocated 10x Nexus Fiber ONT X2 · Issued B101000000000001.',
        ),
      ],
    ),
    OrderModel(
      code: 'B0000000004',
      requestId: 102,
      status: 'Pending',
      customerName: 'VietTech Solutions Ltd',
      customerCode: 'CUS-000002',
      customerPhone: '+842838221100',
      cityCode: '102',
      address: '120 Le Loi, District 1, HCMC',
      planName: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      connectionCount: 15,
      snapshotPrice: 620.00,
      hasNexusLandline: false,
      createdAt: '2026-12-01 09:45 UTC',
      depositStatus: 'Uncollected',
      depositCollected: 0.00,
      depositRequired: 3750.00,
      bulkDiscountPercent: 50,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-12-01 09:45 UTC',
          actor: 'retail.demo',
          note: 'Awaiting technical site feasibility survey (15 lines).',
        ),
      ],
    ),
    OrderModel(
      code: 'D0000000002',
      requestId: 103,
      status: 'Feasible',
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
      createdAt: '2026-11-28 11:10 UTC',
      depositStatus: 'Collected',
      depositCollected: 325.00,
      depositRequired: 325.00,
      bulkDiscountPercent: 0,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-11-28 11:10 UTC',
          actor: 'retail.demo',
          note: 'Dial-Up order created without existing Nexus Landline.',
        ),
        OrderTimelineEntry(
          status: 'Feasible',
          at: '2026-11-29 06:30 UTC',
          actor: 'technical.demo',
          note: 'Distance, server pool & new Landline pair verified feasible.',
        ),
      ],
    ),
    OrderModel(
      code: 'B0000000005',
      requestId: 106,
      status: 'Feasible',
      customerName: 'VietTech Solutions Ltd',
      customerCode: 'CUS-000002',
      customerPhone: '+842838221100',
      cityCode: '102',
      address: '120 Le Loi, District 1, HCMC',
      planName: 'BB Corporate Yearly',
      type: ServiceType.broadband,
      connectionCount: 51,
      snapshotPrice: 2400.00,
      hasNexusLandline: false,
      createdAt: '2026-12-01 15:00 UTC',
      depositStatus: 'Waived',
      depositCollected: 0.00,
      depositRequired: 0.00,
      bulkDiscountPercent: 100,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-12-01 15:00 UTC',
          actor: 'retail.demo',
          note: '51+ corporate lines · 100% security deposit waived.',
        ),
        OrderTimelineEntry(
          status: 'Feasible',
          at: '2026-12-02 03:20 UTC',
          actor: 'technical.demo',
          note: 'Trunk capacity verified; ready for immediate activation.',
        ),
      ],
    ),
    OrderModel(
      code: 'T0000000003',
      requestId: 98,
      status: 'NotFeasible',
      customerName: 'Horizon Logistics JSC',
      customerCode: 'CUS-000004',
      customerPhone: '+842253889900',
      cityCode: '104',
      address: '88 Lach Tray, Ngo Quyen, Hai Phong',
      planName: 'Landline STD Monthly',
      type: ServiceType.landline,
      connectionCount: 2,
      snapshotPrice: 75.00,
      hasNexusLandline: false,
      createdAt: '2026-11-10 10:00 UTC',
      depositStatus: 'RefundPending',
      depositCollected: 500.00,
      depositRequired: 500.00,
      bulkDiscountPercent: 0,
      timeline: [
        OrderTimelineEntry(
          status: 'Pending',
          at: '2026-11-10 10:00 UTC',
          actor: 'retail.demo',
          note: 'Landline STD installation request registered.',
        ),
        OrderTimelineEntry(
          status: 'NotFeasible',
          at: '2026-11-12 07:15 UTC',
          actor: 'technical.demo',
          note: 'Last-mile conduit distance (4.2 km) exceeds 3.5 km threshold.',
        ),
      ],
    ),
  ];

  static const List<ConnectionModel> connections = [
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
    ),
    ConnectionModel(
      id: 2,
      accountId: 'D102000000000009',
      orderCode: 'D0000000009',
      customerName: 'Tran Minh B',
      customerPhone: '+84912345678',
      cityCode: '102',
      planName: 'Dial-Up 60 Hours',
      type: ServiceType.dialUp,
      status: 'TemporarilyInactive',
      activatedAt: '2026-10-02 09:00 UTC',
      equipmentName: 'VDSL2 Dual-Band Modem',
      connectionCount: 1,
      depositHeld: 325.00,
      refundStatus: 'Held',
    ),
    ConnectionModel(
      id: 3,
      accountId: 'T103000000000004',
      orderCode: 'T0000000004',
      customerName: 'Nguyen Lan Anh',
      customerPhone: '+84905112233',
      cityCode: '103',
      planName: 'Landline Local',
      type: ServiceType.landline,
      status: 'PermanentlyInactive',
      activatedAt: '2026-08-14 08:00 UTC',
      equipmentName: 'Landline Desk Handset',
      connectionCount: 2,
      depositHeld: 500.00,
      refundStatus: 'Pending',
    ),
  ];

  static const List<EquipmentModel> equipment = [
    EquipmentModel(
      id: 1,
      name: 'Nexus Fiber ONT X2',
      description: 'Dual-band Wi-Fi 6 optical network terminal',
      quantityInStock: 24,
      replacementPrice: 120.00,
      allocatedCount: 42,
      serviceType: ServiceType.broadband,
    ),
    EquipmentModel(
      id: 2,
      name: 'VDSL2 Dual-Band Modem',
      description: 'Multi-mode VDSL2 & Dial-Up fallback gateway',
      quantityInStock: 18,
      replacementPrice: 75.00,
      allocatedCount: 19,
      serviceType: ServiceType.dialUp,
    ),
    EquipmentModel(
      id: 3,
      name: 'Enterprise Rack Router',
      description: '1U rackmount dual-WAN corporate edge router',
      quantityInStock: 3,
      replacementPrice: 340.00,
      allocatedCount: 12,
      serviceType: ServiceType.broadband,
    ),
    EquipmentModel(
      id: 4,
      name: 'Landline Desk Handset',
      description: 'HD voice desk phone with caller ID & STD lock',
      quantityInStock: 4,
      replacementPrice: 45.00,
      allocatedCount: 28,
      serviceType: ServiceType.landline,
    ),
  ];

  static const List<BillingAccountModel> billingAccounts = [
    BillingAccountModel(
      accountId: 'B101000000000001',
      orderCode: 'B0000000001',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      planName: 'BB Basic (10 Lines)',
      type: ServiceType.broadband,
      cityCode: '101',
      connectionCount: 10,
      connectionStatus: 'Active',
      invoiceStatus: 'Unpaid',
      currentTotal: 2525.40,
      currentPaid: 0.00,
      currentDue: 2525.40,
      depositHeld: 3750.00,
      refundStatus: 'Held',
      latestInvoiceId: 202,
      latestInvoiceNumber: 'INV-2026-1201',
      invoices: [
        InvoiceModel(
          id: 202,
          invoiceNumber: 'INV-2026-1201',
          periodLabel: 'Dec 2026 · Current Cycle',
          rentalAmount: 2250.00,
          callUsageAmount: 0.00,
          equipmentFee: 0.00,
          taxAmount: 275.40,
          previousDueBalance: 0.00,
          totalAmount: 2525.40,
          paidAmount: 0.00,
          dueAmount: 2525.40,
          status: 'Unpaid',
        ),
        InvoiceModel(
          id: 198,
          invoiceNumber: 'INV-2026-1101',
          periodLabel: 'Nov 2026 · Initial Cycle',
          rentalAmount: 2250.00,
          callUsageAmount: 0.00,
          equipmentFee: 0.00,
          taxAmount: 275.40,
          previousDueBalance: 0.00,
          totalAmount: 2525.40,
          paidAmount: 2525.40,
          dueAmount: 0.00,
          status: 'Paid',
        ),
      ],
      payments: [
        PaymentRecordModel(
          id: 1,
          receiptCode: 'PAY-0000000001',
          invoiceNumber: 'INV-2026-1101',
          amount: 2525.40,
          paidAt: '2026-11-21 10:15 UTC',
          channel: 'RetailOutlet',
          actor: 'retail.demo',
          note: 'Settled in full at Retail Outlet #101',
        ),
      ],
    ),
    BillingAccountModel(
      accountId: 'D102000000000009',
      orderCode: 'D0000000009',
      customerName: 'Tran Minh B',
      customerCode: 'CUS-000001',
      planName: 'Dial-Up 60 Hours',
      type: ServiceType.dialUp,
      cityCode: '102',
      connectionCount: 1,
      connectionStatus: 'TemporarilyInactive',
      invoiceStatus: 'Unpaid',
      currentTotal: 145.91,
      currentPaid: 0.00,
      currentDue: 145.91,
      depositHeld: 325.00,
      refundStatus: 'Held',
      latestInvoiceId: 205,
      latestInvoiceNumber: 'INV-2026-1204',
      invoices: [
        InvoiceModel(
          id: 205,
          invoiceNumber: 'INV-2026-1204',
          periodLabel: 'Dec 2026 · Current Cycle',
          rentalAmount: 130.00,
          callUsageAmount: 0.00,
          equipmentFee: 0.00,
          taxAmount: 15.91,
          previousDueBalance: 0.00,
          totalAmount: 145.91,
          paidAmount: 0.00,
          dueAmount: 145.91,
          status: 'Unpaid',
        ),
      ],
      payments: [],
    ),
    BillingAccountModel(
      accountId: 'T103000000000004',
      orderCode: 'T0000000004',
      customerName: 'Nguyen Lan Anh',
      customerCode: 'CUS-000003',
      planName: 'Landline Local (2 Lines)',
      type: ServiceType.landline,
      cityCode: '103',
      connectionCount: 2,
      connectionStatus: 'PermanentlyInactive',
      invoiceStatus: 'Paid',
      currentTotal: 101.02,
      currentPaid: 101.02,
      currentDue: 0.00,
      depositHeld: 500.00,
      refundStatus: 'Pending',
      latestInvoiceId: 190,
      latestInvoiceNumber: 'INV-2026-1008',
      invoices: [
        InvoiceModel(
          id: 190,
          invoiceNumber: 'INV-2026-1008',
          periodLabel: 'Oct 2026 · Final Cycle',
          rentalAmount: 90.00,
          callUsageAmount: 0.00,
          equipmentFee: 0.00,
          taxAmount: 11.02,
          previousDueBalance: 0.00,
          totalAmount: 101.02,
          paidAmount: 101.02,
          dueAmount: 0.00,
          status: 'Paid',
        ),
      ],
      payments: [
        PaymentRecordModel(
          id: 2,
          receiptCode: 'PAY-0000000002',
          invoiceNumber: 'INV-2026-1008',
          amount: 101.02,
          paidAt: '2026-10-29 09:05 UTC',
          channel: 'CityOffice',
          actor: 'billing.demo',
          note: 'Final settlement prior to termination',
        ),
      ],
    ),
  ];

  static const List<DepositLedgerModel> deposits = [
    DepositLedgerModel(
      orderCode: 'B0000000001',
      accountId: 'B101000000000001',
      customerName: 'Tran Minh B',
      type: ServiceType.broadband,
      connectionCount: 10,
      orderStatus: 'Connected',
      grossDeposit: 5000.00,
      bulkDiscountPercent: 25,
      requiredAmount: 3750.00,
      collectedAmount: 3750.00,
      refundedAmount: 0.00,
      status: 'Collected',
      lastUpdated: '2026-11-19 10:20 UTC',
      transactions: [
        DepositTransactionModel(
          id: 1,
          kind: 'Collection',
          amount: 3750.00,
          reference: 'DEP-RCP-0001',
          method: 'BankTransfer',
          actor: 'billing.demo',
          at: '2026-11-19 10:20 UTC',
          note: 'Verified corporate deposit receipt.',
          collectedAfter: 3750.00,
          refundedAfter: 0.00,
        ),
      ],
    ),
    DepositLedgerModel(
      orderCode: 'B0000000004',
      accountId: null,
      customerName: 'VietTech Solutions Ltd',
      type: ServiceType.broadband,
      connectionCount: 15,
      orderStatus: 'Pending',
      grossDeposit: 7500.00,
      bulkDiscountPercent: 50,
      requiredAmount: 3750.00,
      collectedAmount: 0.00,
      refundedAmount: 0.00,
      status: 'Uncollected',
      lastUpdated: '2026-12-01 09:45 UTC',
    ),
    DepositLedgerModel(
      orderCode: 'D0000000002',
      accountId: null,
      customerName: 'Nguyen Lan Anh',
      type: ServiceType.dialUp,
      connectionCount: 1,
      orderStatus: 'Feasible',
      grossDeposit: 325.00,
      bulkDiscountPercent: 0,
      requiredAmount: 325.00,
      collectedAmount: 325.00,
      refundedAmount: 0.00,
      status: 'Collected',
      lastUpdated: '2026-11-29 14:15 UTC',
    ),
    DepositLedgerModel(
      orderCode: 'B0000000005',
      accountId: null,
      customerName: 'VietTech Solutions Ltd',
      type: ServiceType.broadband,
      connectionCount: 51,
      orderStatus: 'Feasible',
      grossDeposit: 25500.00,
      bulkDiscountPercent: 100,
      requiredAmount: 0.00,
      collectedAmount: 0.00,
      refundedAmount: 0.00,
      status: 'Waived',
      lastUpdated: '2026-12-01 15:00 UTC',
    ),
    DepositLedgerModel(
      orderCode: 'T0000000004',
      accountId: 'T103000000000004',
      customerName: 'Nguyen Lan Anh',
      type: ServiceType.landline,
      connectionCount: 2,
      orderStatus: 'Connected',
      connectionStatus: 'PermanentlyInactive',
      grossDeposit: 500.00,
      bulkDiscountPercent: 0,
      requiredAmount: 500.00,
      collectedAmount: 500.00,
      refundedAmount: 0.00,
      status: 'RefundPending',
      lastUpdated: '2026-11-25 17:00 UTC',
      transactions: [
        DepositTransactionModel(
          id: 2,
          kind: 'Collection',
          amount: 500.00,
          reference: 'DEP-RCP-0004',
          method: 'Cash',
          actor: 'billing.demo',
          at: '2026-08-12 09:30 UTC',
          note: 'Initial security deposit verified.',
          collectedAfter: 500.00,
          refundedAfter: 0.00,
        ),
      ],
    ),
  ];

  static const List<PlanChangeRequestModel> planChanges = [
    PlanChangeRequestModel(
      id: 301,
      accountId: 'B101000000000001',
      customerName: 'Tran Minh B',
      currentPlanName: 'BB Basic',
      targetPlanName: 'BB Pro Quarterly',
      type: ServiceType.broadband,
      requestedBy: 'retail.demo',
      requestedAt: '2026-12-02 08:30 UTC',
      status: 'Pending',
      note: 'Client upgrading 10-line branch to 8 Mbps SLA.',
      connectionId: 1,
      currentPlanId: 1,
      currentPlanPrice: 225.00,
      targetPlanId: 2,
      targetPlanPrice: 620.00,
    ),
    PlanChangeRequestModel(
      id: 302,
      accountId: 'D102000000000009',
      customerName: 'Tran Minh B',
      currentPlanName: 'Dial-Up 60 Hours',
      targetPlanName: 'Dial-Up Unlimited',
      type: ServiceType.dialUp,
      requestedBy: 'customer.demo',
      requestedAt: '2026-12-01 19:20 UTC',
      status: 'Pending',
      note: 'Need unmetered hours before month-end audit.',
      connectionId: 2,
      currentPlanId: 4,
      currentPlanPrice: 130.00,
      targetPlanId: 5,
      targetPlanPrice: 360.00,
    ),
  ];

  static const List<StaffAccountModel> staffAccounts = [
    StaffAccountModel(
      id: 1,
      username: 'admin.demo',
      displayName: 'Operations Lead',
      role: 'Admin',
      shopName: 'HQ Central',
      active: true,
    ),
    StaffAccountModel(
      id: 2,
      username: 'retail.demo',
      displayName: 'Retail Outlet #101',
      role: 'Retail',
      shopName: 'Hanoi Ba Dinh Shop',
      active: true,
      retailShopId: 1,
    ),
    StaffAccountModel(
      id: 3,
      username: 'technical.demo',
      displayName: 'Field Ops Engineer',
      role: 'Technical',
      shopName: 'North Tech Hub',
      active: true,
    ),
    StaffAccountModel(
      id: 4,
      username: 'billing.demo',
      displayName: 'Accounts Officer',
      role: 'Billing',
      shopName: 'City Office Billing',
      active: true,
    ),
    StaffAccountModel(
      id: 5,
      username: 'techlead.demo',
      displayName: 'TechLead Demo',
      role: 'TechLead',
      shopName: 'North Tech Hub',
      active: true,
    ),
    StaffAccountModel(
      id: 6,
      username: 'retail.danang',
      displayName: 'Da Nang Counter #2',
      role: 'Retail',
      shopName: 'Da Nang Center',
      active: false,
      retailShopId: 2,
    ),
    StaffAccountModel(
      id: 7,
      username: 'customer.demo',
      displayName: 'Tran Minh B',
      role: 'Customer',
      shopName: 'HQ Central',
      active: true,
      customerId: 1,
    ),
  ];

  static String cityName(String code) => cities
      .firstWhere(
        (c) => c.code == code,
        orElse: () => CityModel(code: code, name: 'City $code'),
      )
      .name;
}
