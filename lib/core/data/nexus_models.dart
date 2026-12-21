import 'package:app_nexus_service/mock/nexus_mock_data.dart';

export 'package:app_nexus_service/mock/nexus_mock_data.dart';

const double kNexusServiceTaxRate = 0.1224;
const String kExtraCableItemName = 'Extra Cable Pulling';
const String kExtraCableUnit = 'm';
const double kFreeCableAllowanceMeters = 100.0;
const double kExtraCableRatePerMeterUsd = 0.1;
const int kOrderWorkflowStepCount = 8;

/// Banker's rounding (half-to-even) to 2 decimal places matching C# `decimal.Round`.
double roundUsd(double value) {
  if (value.isNaN || value.isInfinite) return 0.0;
  final sign = value < 0 ? -1 : 1;
  final scaled = double.parse((value.abs() * 100).toStringAsFixed(6));
  final floorVal = scaled.floor();
  final frac = scaled - floorVal;
  final int rounded;
  if ((frac - 0.5).abs() < 1e-9) {
    rounded = floorVal.isEven ? floorVal : floorVal + 1;
  } else {
    rounded = scaled.round();
  }
  return sign * (rounded / 100.0);
}

double computeNexusServiceTax(double subtotal) =>
    roundUsd(subtotal * kNexusServiceTaxRate);

/// Computes billable extra cable meters above the 100m free allowance (`<= 100m` -> `0.0`).
double computeBillableExtraCableMeters(double distanceMeters) {
  if (!distanceMeters.isFinite ||
      distanceMeters <= kFreeCableAllowanceMeters) {
    return 0.0;
  }
  return roundUsd(distanceMeters - kFreeCableAllowanceMeters);
}

/// Computes pro-rated `$1.00 / 10m` (`$0.10/m`) extra cable pulling fee.
double computeExtraCableFee(double meters) =>
    meters <= 0 ? 0.0 : roundUsd(meters * kExtraCableRatePerMeterUsd);

/// Formats a plan billing cycle suffix matching Web `formatPlanCycleSuffix`.
String formatPlanCycleSuffix(int? validityMonths) => switch (validityMonths) {
      1 => '/mo',
      3 => '/3 mo',
      6 => '/6 mo',
      12 => '/yr',
      _ => '/cycle',
    };

final RegExp _parentheticalPriceRegex = RegExp(r'\s*\([^)]*\$[^)]*\)');
final RegExp _inlinePriceSegmentRegex = RegExp(
  r'\s*(?:[·•,;|-]\s*)?\$[\d,.]+(?:\s*\/\s*[a-zA-Z0-9]+)?',
);
final RegExp _autoCalculatedPriceNoteRegex = RegExp(
  r'^auto-calculated\s+at\b',
  caseSensitive: false,
);

/// Removes currency/rate segments from notes for price-free Technical & Tech-Lead views.
/// Returns an empty string when no non-pricing text remains.
String stripPricingFromNote(String note) {
  final trimmed = note.trim();
  if (trimmed.isEmpty || _autoCalculatedPriceNoteRegex.hasMatch(trimmed)) {
    return '';
  }
  var cleaned = trimmed
      .replaceAll(_parentheticalPriceRegex, '')
      .replaceAll(_inlinePriceSegmentRegex, '');
  final hadPriceRemoved = cleaned != trimmed;
  cleaned = cleaned
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .replaceAll(RegExp(r'[\s·•,;-]+$'), '');
  if (hadPriceRemoved) {
    cleaned = cleaned.replaceFirst(RegExp(r'^[\s·•,;-]+'), '');
  }
  return cleaned.trim();
}

/// Formats an ISO-8601 timestamp into a concise UTC label (`YYYY-MM-DD HH:mm UTC`).
String formatUtcLabel(String? iso) {
  if (iso == null) return '—';
  final trimmed = iso.trim();
  if (trimmed.isEmpty) return '—';
  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return trimmed;
  final utc = parsed.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${utc.year}-${two(utc.month)}-${two(utc.day)} ${two(utc.hour)}:${two(utc.minute)} UTC';
}

/// Formats a line count cleanly with singular/plural agreement.
String formatLineCount(int count) => count == 1 ? '1 line' : '$count lines';

/// Formats a quantity without trailing fractional zeros (e.g. `13`, `13.5`, `13.25`).
String formatQuantity(double value) {
  if (!value.isFinite) return '0';
  final rounded = double.parse(value.toStringAsFixed(2));
  if (rounded == rounded.roundToDouble()) {
    return rounded.round().toString();
  }
  return rounded.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Formats an ISO-8601 or UTC label timestamp into concise local time (`Apr 12, 16:30`).
String formatLocalTimestamp(String? raw) {
  if (raw == null) return '—';
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == '—') return '—';
  var parsed = DateTime.tryParse(trimmed);
  if (parsed == null && trimmed.endsWith(' UTC')) {
    final normalized =
        '${trimmed.substring(0, trimmed.length - 4).replaceFirst(' ', 'T')}:00Z';
    parsed = DateTime.tryParse(normalized);
  }
  if (parsed == null) return formatUtcLabel(trimmed);
  final local = parsed.toLocal();
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int v) => v.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day}, ${two(local.hour)}:${two(local.minute)}';
}

/// Formats an ISO-8601 or UTC label timestamp into a concise calendar date (`Dec 28, 2026`).
String formatShortDate(String? raw) {
  if (raw == null) return '—';
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == '—') return '—';
  var parsed = DateTime.tryParse(trimmed);
  if (parsed == null && trimmed.endsWith(' UTC')) {
    final normalized =
        '${trimmed.substring(0, trimmed.length - 4).replaceFirst(' ', 'T')}:00Z';
    parsed = DateTime.tryParse(normalized);
  }
  if (parsed == null) return trimmed;
  final local = parsed.toLocal();
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}

/// Formats an ISO-8601 timestamp into concise relative wording (`Just now`, `5m ago`, `2h ago`, `3d ago`).
String formatRelativeTimestamp(String? raw, {DateTime? now}) {
  if (raw == null) return '—';
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed == '—') return '—';
  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return formatLocalTimestamp(trimmed);
  final ref = (now ?? DateTime.now()).toUtc();
  final diff = ref.difference(parsed.toUtc());
  if (diff.isNegative || diff.inSeconds < 45) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatLocalTimestamp(trimmed);
}

/// Maps a backend Web or Mobile notification route to a validated in-app GoRouter route for [role].
///
/// Rejects external schemes, backslashes, traversal segments (raw or percent-encoded),
/// and routes outside the signed-in [role]'s mobile shell.
String? mapNotificationRouteToMobile(
  String? rawRoute,
  NexusRole role, {
  String? title,
}) {
  if (rawRoute == null || role == NexusRole.public) return null;
  final trimmed = rawRoute.trim();
  if (trimmed.isEmpty) return null;
  if (!trimmed.startsWith('/') ||
      trimmed.startsWith('//') ||
      trimmed.contains('\\') ||
      trimmed.contains('://')) {
    return null;
  }

  final rawPath = trimmed.split(RegExp(r'[?#]')).first;
  for (final segment in rawPath.split('/')) {
    if (segment == '.' || segment == '..') return null;
    try {
      final decoded = Uri.decodeComponent(segment).trim();
      if (decoded == '.' ||
          decoded == '..' ||
          decoded.contains('/') ||
          decoded.contains('\\')) {
        return null;
      }
    } on ArgumentError {
      return null;
    }
  }

  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  var path = uri.path.toLowerCase();
  if (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  final lowerTitle = (title ?? '').toLowerCase();

  return switch (role) {
    NexusRole.public => null,
    NexusRole.customer => switch (path) {
        '/customer/billing' || '/customer/bills' => '/customer/bills',
        '/customer/orders' => '/customer/orders',
        '/customer/overview' || '/customer/support' => '/customer/overview',
        _ when path.startsWith('/customer/orders/') => '/customer/orders',
        _ => null,
      },
    NexusRole.retail => switch (path) {
        '/retail/customers' => '/retail/customers',
        '/retail/collections' || '/retail/billing' => '/retail/collections',
        '/retail/orders' ||
        '/retail/requests' ||
        '/retail/lifecycle' ||
        '/retail/plan-changes' ||
        '/retail/queries' =>
          '/retail/orders',
        _ when path.startsWith('/retail/orders/') => '/retail/orders',
        _ => null,
      },
    NexusRole.technical => () {
        if (path == '/technical/survey' ||
            path == '/technical/assessments' ||
            path.startsWith('/technical/assessments/')) {
          return '/technical/survey';
        }
        if (path == '/technical/install') return '/technical/install';
        if (path == '/technical/connections') {
          if (lowerTitle.contains('install') || lowerTitle.contains('rework')) {
            return '/technical/install';
          }
          return '/technical/lifecycle';
        }
        if (path == '/technical/lifecycle' ||
            path == '/technical/plan-changes') {
          return '/technical/lifecycle';
        }
        return null;
      }(),
    NexusRole.techLead => switch (path) {
        '/tech-lead/surveys' || '/techlead/review' => '/techlead/review',
        '/tech-lead/activations' ||
        '/techlead/activate' =>
          '/techlead/activate',
        '/tech-lead/plan-changes' ||
        '/tech-lead/connections' ||
        '/tech-lead/lifecycle' ||
        '/techlead/lifecycle' =>
          '/techlead/lifecycle',
        _ => null,
      },
    NexusRole.billing => switch (path) {
        '/billing/confirmations' => '/billing/confirmations',
        '/billing/deposits' => '/billing/deposits',
        '/billing/accounts' => '/billing/accounts',
        _ => null,
      },
    NexusRole.admin => switch (path) {
        '/admin/plan-changes' => '/admin/catalog?tab=plan-changes',
        '/admin/lifecycle-requests' => '/admin/catalog?tab=lifecycle',
        '/admin/purchases' || '/admin/catalog' => '/admin/catalog',
        '/admin/directory' || '/admin/customers' => '/admin/directory',
        '/admin/overview' || '/admin/queries' => '/admin/overview',
        _ => null,
      },
  };
}

/// Converts backend payment channel codes into plain English labels.
String friendlyChannelLabel(String channel) => switch (channel.trim()) {
      'CustomerPortal' => 'Online Payment',
      'PayPal' => 'PayPal',
      'RetailOutlet' => 'Store Counter',
      'CityOffice' => 'Billing Office',
      'Advance' => 'Advance Credit',
      _ => channel,
    };

/// Converts backend payment method codes into plain English labels.
String friendlyMethodLabel(String method) => switch (method.trim()) {
      'BankTransfer' => 'Bank Transfer',
      'PayPal' => 'PayPal',
      'AdvanceCredit' => 'Advance Credit',
      'NoCharge' => 'No Charge',
      'Waiver' => 'Bulk Waiver',
      _ => method,
    };

/// Converts backend refund status codes into plain English labels.
String friendlyRefundStatusLabel(String status) => switch (status.trim()) {
      'None' => 'None',
      'Pending' || 'RefundPending' => 'Refund Pending',
      'Refunded' => 'Refunded',
      _ => status,
    };

/// Converts backend order statuses into plain English labels.
String friendlyOrderStatusLabel(String status) => switch (status.trim()) {
      'Pending' => 'Pending Deposit',
      'PendingInitialBilling' => 'Deposit Review',
      'SurveyPending' => 'Ready for Survey',
      'SurveySubmitted' => 'Survey Review',
      'PendingFinalBilling' => 'Final Payment',
      'ReadyForInstallation' => 'Ready to Install',
      'InstallationSubmitted' => 'Install Review',
      'Connected' => 'Connected',
      'NotFeasible' => 'Not Feasible',
      'Cancelled' => 'Cancelled',
      'Feasible' => 'Feasible',
      _ => status,
    };

/// Maps an 8-step order status to its 0..7 stepper index (-1 for Cancelled/NotFeasible).
int orderWorkflowStepIndex(String status) => switch (status.trim()) {
      'Pending' => 0,
      'PendingInitialBilling' => 1,
      'SurveyPending' => 2,
      'SurveySubmitted' => 3,
      'PendingFinalBilling' => 4,
      'ReadyForInstallation' => 5,
      'InstallationSubmitted' => 6,
      'Connected' => 7,
      _ => -1,
    };

/// Maps order and legacy connection statuses onto the 0..7 workflow step index.
int resolveOrderWorkflowStepIndex(String status) {
  final idx = orderWorkflowStepIndex(status);
  if (idx >= 0) return idx;
  return switch (status.trim()) {
    'Feasible' => 3,
    'TemporarilyInactive' || 'PermanentlyInactive' => 7,
    _ => -1,
  };
}

/// Computes normalized 0..1 progress for order and connection lifecycle statuses.
double resolveOrderWorkflowProgress(String status) {
  final normalized = status.trim();
  if (normalized == 'Active' ||
      normalized == 'TemporarilyInactive' ||
      normalized == 'PermanentlyInactive') {
    return 1.0;
  }
  if (normalized == 'Feasible') {
    return 0.5;
  }
  final idx = orderWorkflowStepIndex(normalized);
  if (idx >= 0) {
    return (idx + 1) / kOrderWorkflowStepCount;
  }
  return 0.15;
}

/// Human-readable stage title across all order and lifecycle statuses.
String orderWorkflowStageLabel(String status) => switch (status.trim()) {
      'RejectedForResurvey' => 'Re-Survey Needed',
      'RejectedForRework' => 'Rework Needed',
      'Active' => 'Active',
      'TemporarilyInactive' => 'Temporarily Inactive',
      'PermanentlyInactive' => 'Closed',
      _ => friendlyOrderStatusLabel(status),
    };

/// Short 1-line next-step guidance for order cards and detail sheets.
String orderWorkflowNextCue(String status) => switch (status.trim()) {
      'Pending' => 'Next: Retail collects advance deposit',
      'PendingInitialBilling' => 'Next: Billing verifies deposit',
      'SurveyPending' => 'Next: Technical completes site survey',
      'SurveySubmitted' => 'Next: Tech-Lead reviews site survey',
      'RejectedForResurvey' => 'Next: Technical submits updated site survey',
      'PendingFinalBilling' => 'Next: Retail collects extra fee & Billing verifies',
      'ReadyForInstallation' => 'Next: Technical completes installation',
      'InstallationSubmitted' => 'Next: Tech-Lead activates service',
      'RejectedForRework' => 'Next: Technical completes rework & re-submits',
      'Feasible' => 'Next: Technical completes installation',
      'Connected' || 'Active' => 'Service active · Managed by Billing & Technical',
      'TemporarilyInactive' => 'Suspended · Tech-Lead can reactivate connection',
      'PermanentlyInactive' => 'Connection permanently closed',
      'NotFeasible' => 'Site not feasible · Billing handles deposit refund',
      'Cancelled' => 'Order cancelled · Billing handles deposit refund',
      _ => 'Stage: ${orderWorkflowStageLabel(status)}',
    };

String? _formatOptionalUtcLabel(dynamic raw) {
  if (raw == null) return null;
  final str = raw.toString().trim();
  if (str.isEmpty) return null;
  return formatUtcLabel(str);
}

Map<String, dynamic> _asJsonMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return const <String, dynamic>{};
}

List<Map<String, dynamic>> _asJsonList(dynamic raw) {
  if (raw is! List) return const <Map<String, dynamic>>[];
  return raw.map(_asJsonMap).toList();
}

int _asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

int? _asNullableInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

double _asDouble(dynamic v, [double fallback = 0.0]) {
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? fallback;
}

double? _asNullableDouble(dynamic v) {
  if (v == null) return null;
  if (v is double) return v;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

bool _asBool(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is String) {
    final lower = v.trim().toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  if (v is num) return v != 0;
  return fallback;
}

bool? _asNullableBool(dynamic v) {
  if (v == null) return null;
  return _asBool(v);
}

String? _asNullableString(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Active server session state from `GET /api/session`.
class SessionState {
  const SessionState({
    this.csrfToken,
    this.username,
    this.displayName,
    this.role,
    this.customerId,
    this.customerCode,
  });

  static const SessionState anonymous = SessionState();

  final String? csrfToken;
  final String? username;
  final String? displayName;
  final String? role;
  final int? customerId;
  final String? customerCode;

  bool get isAuthenticated =>
      username != null &&
      username!.trim().isNotEmpty &&
      role != null &&
      role!.trim().isNotEmpty;

  NexusRole get nexusRole {
    final normalized = (role ?? '').trim().toLowerCase();
    return switch (normalized) {
      'customer' => NexusRole.customer,
      'retail' => NexusRole.retail,
      'technical' => NexusRole.technical,
      'techlead' => NexusRole.techLead,
      'billing' => NexusRole.billing,
      'admin' => NexusRole.admin,
      _ => NexusRole.public,
    };
  }

  factory SessionState.fromJson(Map<String, dynamic> json) {
    return SessionState(
      csrfToken: _asNullableString(json['csrfToken']),
      username: _asNullableString(json['username']),
      displayName: _asNullableString(json['displayName']),
      role: _asNullableString(json['role']),
      customerId: _asNullableInt(json['customerId']),
      customerCode: _asNullableString(json['customerCode']),
    );
  }
}

/// Public equipment item from `GET /api/public/equipment`.
class PublicEquipmentModel {
  const PublicEquipmentModel({
    required this.id,
    required this.name,
    required this.description,
    required this.replacementPrice,
    this.inStock = true,
  });

  final int id;
  final String name;
  final String description;
  final double replacementPrice;
  final bool inStock;

  factory PublicEquipmentModel.fromJson(Map<String, dynamic> json) {
    return PublicEquipmentModel(
      id: _asInt(json['id']),
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      replacementPrice: _asDouble(json['replacementPrice']),
      inStock: _asBool(json['inStock'], true),
    );
  }
}

/// Authenticated staff self-service profile (`StaffProfileView`) from `GET`/`PUT /api/me`.
class StaffProfileModel {
  const StaffProfileModel({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.active,
    this.retailShopId,
    this.retailShopCode,
    this.retailShopName,
    this.retailShopCityCode,
  });

  final int id;
  final String username;
  final String displayName;
  final String role;
  final bool active;
  final int? retailShopId;
  final String? retailShopCode;
  final String? retailShopName;
  final String? retailShopCityCode;

  factory StaffProfileModel.fromJson(Map<String, dynamic> json) {
    return StaffProfileModel(
      id: _asInt(json['id']),
      username: json['username']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      active: _asBool(json['active'], true),
      retailShopId: _asNullableInt(json['retailShopId']),
      retailShopCode: _asNullableString(json['retailShopCode']),
      retailShopName: _asNullableString(json['retailShopName']),
      retailShopCityCode: _asNullableString(json['retailShopCityCode']),
    );
  }
}

/// Connection lifecycle change request (`ConnectionLifecycleRequestView`) from `/api/lifecycle-requests`.
class ConnectionLifecycleRequestModel {
  const ConnectionLifecycleRequestModel({
    required this.id,
    required this.connectionId,
    this.accountId,
    required this.customerName,
    required this.customerPhone,
    required this.serviceType,
    required this.planName,
    required this.currentConnectionStatus,
    required this.action,
    this.reason,
    required this.status,
    required this.requestedAt,
    this.requestedById,
    this.requestedByName,
    this.requestedByRole,
    this.reviewedById,
    this.reviewedByName,
    this.reviewedAt,
    this.reviewNote,
  });

  final int id;
  final int connectionId;
  final String? accountId;
  final String customerName;
  final String customerPhone;
  final String serviceType;
  final String planName;
  final String currentConnectionStatus;
  final String action; // Suspend | Reactivate | Terminate
  final String? reason;
  final String status; // Pending | Approved | Rejected
  final String requestedAt;
  final int? requestedById;
  final String? requestedByName;
  final String? requestedByRole;
  final int? reviewedById;
  final String? reviewedByName;
  final String? reviewedAt;
  final String? reviewNote;

  factory ConnectionLifecycleRequestModel.fromJson(Map<String, dynamic> json) {
    return ConnectionLifecycleRequestModel(
      id: _asInt(json['id']),
      connectionId: _asInt(json['connectionId']),
      accountId: _asNullableString(json['accountId']),
      customerName: json['customerName']?.toString() ?? '',
      customerPhone: json['customerPhone']?.toString() ?? '',
      serviceType: json['serviceType']?.toString() ?? '',
      planName: json['planName']?.toString() ?? '',
      currentConnectionStatus:
          json['currentConnectionStatus']?.toString() ?? 'Active',
      action: json['action']?.toString() ?? '',
      reason: _asNullableString(json['reason']),
      status: json['status']?.toString() ?? 'Pending',
      requestedAt: formatUtcLabel(json['requestedAt']?.toString()),
      requestedById: _asNullableInt(json['requestedById']),
      requestedByName: _asNullableString(json['requestedByName']),
      requestedByRole: _asNullableString(json['requestedByRole']),
      reviewedById: _asNullableInt(json['reviewedById']),
      reviewedByName: _asNullableString(json['reviewedByName']),
      reviewedAt: _formatOptionalUtcLabel(json['reviewedAt']),
      reviewNote: _asNullableString(json['reviewNote']),
    );
  }
}

/// PayPal Orders v2 checkout payload (`PayPalOrderView`).
class PayPalOrderModel {
  const PayPalOrderModel({
    required this.payPalOrderId,
    required this.approveUrl,
    required this.accountId,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.amount,
    required this.currency,
  });

  final String payPalOrderId;
  final String approveUrl;
  final String accountId;
  final int invoiceId;
  final String invoiceNumber;
  final double amount;
  final String currency;

  factory PayPalOrderModel.fromJson(Map<String, dynamic> json) {
    return PayPalOrderModel(
      payPalOrderId: json['payPalOrderId']?.toString() ?? '',
      approveUrl: json['approveUrl']?.toString() ?? '',
      accountId: json['accountId']?.toString() ?? '',
      invoiceId: _asInt(json['invoiceId']),
      invoiceNumber: json['invoiceNumber']?.toString() ?? '',
      amount: _asDouble(json['amount']),
      currency: json['currency']?.toString() ?? 'USD',
    );
  }
}

/// PayPal Orders v2 capture outcome (`PayPalCaptureView`).
class PayPalCaptureModel {
  const PayPalCaptureModel({
    required this.payPalOrderId,
    required this.captureId,
    this.payerEmail,
    required this.amountPaid,
    required this.currency,
    required this.billing,
  });

  final String payPalOrderId;
  final String captureId;
  final String? payerEmail;
  final double amountPaid;
  final String currency;
  final BillingAccountModel billing;

  factory PayPalCaptureModel.fromJson(Map<String, dynamic> json) {
    return PayPalCaptureModel(
      payPalOrderId: json['payPalOrderId']?.toString() ?? '',
      captureId: json['captureId']?.toString() ?? '',
      payerEmail: _asNullableString(json['payerEmail']),
      amountPaid: _asDouble(json['amountPaid']),
      currency: json['currency']?.toString() ?? 'USD',
      billing: NexusJsonMappers.billingAccountFromJson(
        _asJsonMap(json['billing']),
      ),
    );
  }
}

/// Stock vs. committed order demand projection from `GET /api/admin/equipment-demand`.
class EquipmentDemandModel {
  const EquipmentDemandModel({
    required this.productId,
    required this.productName,
    required this.quantityInStock,
    required this.committedOrdersCount,
    required this.committedQuantity,
    required this.incomingPurchaseOrderQty,
    required this.shortage,
    required this.replacementPrice,
  });

  final int productId;
  final String productName;
  final int quantityInStock;
  final int committedOrdersCount;
  final int committedQuantity;
  final int incomingPurchaseOrderQty;
  final int shortage;
  final double replacementPrice;

  factory EquipmentDemandModel.fromJson(Map<String, dynamic> json) {
    return EquipmentDemandModel(
      productId: _asInt(json['productId']),
      productName: json['productName']?.toString() ?? '',
      quantityInStock: _asInt(json['quantityInStock']),
      committedOrdersCount: _asInt(json['committedOrdersCount']),
      committedQuantity: _asInt(json['committedQuantity']),
      incomingPurchaseOrderQty: _asInt(json['incomingPurchaseOrderQty']),
      shortage: _asInt(json['shortage']),
      replacementPrice: _asDouble(json['replacementPrice']),
    );
  }
}

/// Stage 1 (InitialDeposit) or Stage 2 (InstallationAdjustment) payment record (`OrderStagePaymentView`).
class OrderStagePaymentModel {
  const OrderStagePaymentModel({
    required this.id,
    required this.stage,
    required this.status,
    required this.operationId,
    required this.amount,
    required this.method,
    required this.reference,
    required this.note,
    required this.submittedBy,
    required this.submittedAt,
    this.retailShopId,
    this.confirmedBy,
    this.confirmedAt,
    this.rejectionReason,
    this.refundedAmount = 0,
    this.refundedAt,
    this.refundedBy,
    this.refundReference,
    this.refundNote,
  });

  final int id;
  final String stage; // InitialDeposit | InstallationAdjustment
  final String status; // PendingBilling | Confirmed | Rejected | Refunded
  final String operationId;
  final double amount;
  final String method;
  final String reference;
  final String note;
  final String submittedBy;
  final String submittedAt;
  final int? retailShopId;
  final String? confirmedBy;
  final String? confirmedAt;
  final String? rejectionReason;
  final double refundedAmount;
  final String? refundedAt;
  final String? refundedBy;
  final String? refundReference;
  final String? refundNote;

  factory OrderStagePaymentModel.fromJson(Map<String, dynamic> json) {
    return OrderStagePaymentModel(
      id: _asInt(json['id']),
      stage: json['stage']?.toString() ?? 'InitialDeposit',
      status: json['status']?.toString() ?? 'PendingBilling',
      operationId: json['operationId']?.toString() ?? '',
      amount: _asDouble(json['amount']),
      method: json['method']?.toString() ?? 'Cash',
      reference: json['reference']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      submittedBy: json['submittedBy']?.toString() ?? '',
      submittedAt: formatUtcLabel(json['submittedAt']?.toString()),
      retailShopId: _asNullableInt(json['retailShopId']),
      confirmedBy: _asNullableString(json['confirmedBy']),
      confirmedAt: _formatOptionalUtcLabel(json['confirmedAt']),
      rejectionReason: _asNullableString(json['rejectionReason']),
      refundedAmount: _asDouble(json['refundedAmount']),
      refundedAt: _formatOptionalUtcLabel(json['refundedAt']),
      refundedBy: _asNullableString(json['refundedBy']),
      refundReference: _asNullableString(json['refundReference']),
      refundNote: _asNullableString(json['refundNote']),
    );
  }
}

/// Persisted survey material line item (`SurveyMaterialItemView`).
class SurveyMaterialItemModel {
  const SurveyMaterialItemModel({
    required this.id,
    required this.itemName,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.approvedQuantity,
    required this.approvedUnitPrice,
    this.note,
  });

  final int id;
  final String itemName;
  final String unit;
  final double quantity;
  final double unitPrice;
  final double approvedQuantity;
  final double approvedUnitPrice;
  final String? note;

  double get approvedTotal =>
      roundUsd(approvedQuantity * approvedUnitPrice);

  factory SurveyMaterialItemModel.fromJson(Map<String, dynamic> json) {
    return SurveyMaterialItemModel(
      id: _asInt(json['id']),
      itemName: json['itemName']?.toString() ?? '',
      unit: json['unit']?.toString() ?? 'unit',
      quantity: _asDouble(json['quantity']),
      unitPrice: _asDouble(json['unitPrice']),
      approvedQuantity: _asDouble(json['approvedQuantity']),
      approvedUnitPrice: _asDouble(json['approvedUnitPrice']),
      note: _asNullableString(json['note']),
    );
  }
}

/// Draft material item sent by Technical in `SubmitSurveyReportInput`.
class SurveyMaterialDraft {
  const SurveyMaterialDraft({
    required this.itemName,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    this.note,
  });

  final String itemName;
  final String unit;
  final double quantity;
  final double unitPrice;
  final String? note;

  Map<String, dynamic> toJson() => {
        'itemName': itemName.trim(),
        'unit': unit.trim().isEmpty ? 'unit' : unit.trim(),
        'quantity': quantity,
        'unitPrice': unitPrice,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}

/// Tech-Lead approved quantity/unit price override sent in `ReviewSurveyReportInput`.
class ReviewSurveyMaterialOverride {
  const ReviewSurveyMaterialOverride({
    required this.id,
    required this.approvedQuantity,
    required this.approvedUnitPrice,
  });

  final int id;
  final double approvedQuantity;
  final double approvedUnitPrice;

  Map<String, dynamic> toJson() => {
        'id': id,
        'approvedQuantity': approvedQuantity,
        'approvedUnitPrice': approvedUnitPrice,
      };
}

/// Versioned field survey report (`SurveyReportView`).
class SurveyReportModel {
  const SurveyReportModel({
    required this.id,
    required this.version,
    this.distanceMeters,
    required this.distanceOk,
    required this.serverAvailable,
    this.landlineFeasible,
    this.recommendedProductId,
    this.recommendedProductName,
    required this.proposedEquipmentFee,
    required this.proposedInstallationFee,
    required this.siteNotes,
    this.attachmentDocumentId,
    this.attachmentFileName,
    required this.surveyedBy,
    required this.surveyedAt,
    required this.decision,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    required this.approvedEquipmentFee,
    required this.approvedMaterialFee,
    required this.approvedInstallationFee,
    required this.approvedSubtotal,
    required this.taxRate,
    required this.taxAmount,
    required this.approvedAdditionalTotal,
    required this.materials,
  });

  final int id;
  final int version;
  final double? distanceMeters;
  final bool distanceOk;
  final bool serverAvailable;
  final bool? landlineFeasible;
  final int? recommendedProductId;
  final String? recommendedProductName;
  final double proposedEquipmentFee;
  final double proposedInstallationFee;
  final String siteNotes;
  final int? attachmentDocumentId;
  final String? attachmentFileName;
  final String surveyedBy;
  final String surveyedAt;
  final String decision; // Pending | Approved | RejectedForResurvey | NotFeasible
  final String? reviewedBy;
  final String? reviewedAt;
  final String? reviewNote;
  final double approvedEquipmentFee;
  final double approvedMaterialFee;
  final double approvedInstallationFee;
  final double approvedSubtotal;
  final double taxRate;
  final double taxAmount;
  final double approvedAdditionalTotal;
  final List<SurveyMaterialItemModel> materials;

  factory SurveyReportModel.fromJson(Map<String, dynamic> json) {
    return SurveyReportModel(
      id: _asInt(json['id']),
      version: _asInt(json['version'], 1),
      distanceMeters: _asNullableDouble(json['distanceMeters']),
      distanceOk: _asBool(json['distanceOk']),
      serverAvailable: _asBool(json['serverAvailable']),
      landlineFeasible: _asNullableBool(json['landlineFeasible']),
      recommendedProductId: _asNullableInt(json['recommendedProductId']),
      recommendedProductName: _asNullableString(json['recommendedProductName']),
      proposedEquipmentFee: _asDouble(json['proposedEquipmentFee']),
      proposedInstallationFee: _asDouble(json['proposedInstallationFee']),
      siteNotes: json['siteNotes']?.toString() ?? '',
      attachmentDocumentId: _asNullableInt(json['attachmentDocumentId']),
      attachmentFileName: _asNullableString(json['attachmentFileName']),
      surveyedBy: json['surveyedBy']?.toString() ?? '',
      surveyedAt: formatUtcLabel(json['surveyedAt']?.toString()),
      decision: json['decision']?.toString() ?? 'Pending',
      reviewedBy: _asNullableString(json['reviewedBy']),
      reviewedAt: _formatOptionalUtcLabel(json['reviewedAt']),
      reviewNote: _asNullableString(json['reviewNote']),
      approvedEquipmentFee: _asDouble(json['approvedEquipmentFee']),
      approvedMaterialFee: _asDouble(json['approvedMaterialFee']),
      approvedInstallationFee: _asDouble(json['approvedInstallationFee']),
      approvedSubtotal: _asDouble(json['approvedSubtotal']),
      taxRate: _asDouble(json['taxRate'], kNexusServiceTaxRate),
      taxAmount: _asDouble(json['taxAmount']),
      approvedAdditionalTotal: _asDouble(json['approvedAdditionalTotal']),
      materials: _asJsonList(json['materials'])
          .map(SurveyMaterialItemModel.fromJson)
          .toList(),
    );
  }
}

/// Persisted installation material line item (`InstallationMaterialItemView`).
class InstallationMaterialItemModel {
  const InstallationMaterialItemModel({
    required this.id,
    required this.itemName,
    required this.unit,
    required this.quantity,
    this.note,
  });

  final int id;
  final String itemName;
  final String unit;
  final double quantity;
  final String? note;

  factory InstallationMaterialItemModel.fromJson(Map<String, dynamic> json) {
    return InstallationMaterialItemModel(
      id: _asInt(json['id']),
      itemName: json['itemName']?.toString() ?? '',
      unit: json['unit']?.toString() ?? 'unit',
      quantity: _asDouble(json['quantity']),
      note: _asNullableString(json['note']),
    );
  }
}

/// Draft material item sent by Technical in `SubmitInstallationReportInput`.
class InstallationMaterialDraft {
  const InstallationMaterialDraft({
    required this.itemName,
    required this.unit,
    required this.quantity,
    this.note,
  });

  final String itemName;
  final String unit;
  final double quantity;
  final String? note;

  Map<String, dynamic> toJson() => {
        'itemName': itemName.trim(),
        'unit': unit.trim().isEmpty ? 'unit' : unit.trim(),
        'quantity': quantity,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}

/// Versioned installation & customer handover report (`InstallationReportView`).
class InstallationReportModel {
  const InstallationReportModel({
    required this.id,
    required this.version,
    this.assignedProductId,
    this.assignedProductName,
    this.serialNumber,
    required this.equipmentQuantity,
    this.portOrLineCode,
    required this.signalTestPassed,
    this.measuredSpeedKbps,
    required this.signalNote,
    required this.customerRepresentative,
    required this.customerAccepted,
    required this.handoverNote,
    this.attachmentDocumentId,
    this.attachmentFileName,
    required this.installedBy,
    required this.installedAt,
    required this.decision,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    required this.materials,
  });

  final int id;
  final int version;
  final int? assignedProductId;
  final String? assignedProductName;
  final String? serialNumber;
  final int equipmentQuantity;
  final String? portOrLineCode;
  final bool signalTestPassed;
  final int? measuredSpeedKbps;
  final String signalNote;
  final String customerRepresentative;
  final bool customerAccepted;
  final String handoverNote;
  final int? attachmentDocumentId;
  final String? attachmentFileName;
  final String installedBy;
  final String installedAt;
  final String decision; // Pending | Approved | RejectedForRework
  final String? reviewedBy;
  final String? reviewedAt;
  final String? reviewNote;
  final List<InstallationMaterialItemModel> materials;

  factory InstallationReportModel.fromJson(Map<String, dynamic> json) {
    return InstallationReportModel(
      id: _asInt(json['id']),
      version: _asInt(json['version'], 1),
      assignedProductId: _asNullableInt(json['assignedProductId']),
      assignedProductName: _asNullableString(json['assignedProductName']),
      serialNumber: _asNullableString(json['serialNumber']),
      equipmentQuantity: _asInt(json['equipmentQuantity'], 1),
      portOrLineCode: _asNullableString(json['portOrLineCode']),
      signalTestPassed: _asBool(json['signalTestPassed']),
      measuredSpeedKbps: _asNullableInt(json['measuredSpeedKbps']),
      signalNote: json['signalNote']?.toString() ?? '',
      customerRepresentative: json['customerRepresentative']?.toString() ?? '',
      customerAccepted: _asBool(json['customerAccepted']),
      handoverNote: json['handoverNote']?.toString() ?? '',
      attachmentDocumentId: _asNullableInt(json['attachmentDocumentId']),
      attachmentFileName: _asNullableString(json['attachmentFileName']),
      installedBy: json['installedBy']?.toString() ?? '',
      installedAt: formatUtcLabel(json['installedAt']?.toString()),
      decision: json['decision']?.toString() ?? 'Pending',
      reviewedBy: _asNullableString(json['reviewedBy']),
      reviewedAt: _formatOptionalUtcLabel(json['reviewedAt']),
      reviewNote: _asNullableString(json['reviewNote']),
      materials: _asJsonList(json['materials'])
          .map(InstallationMaterialItemModel.fromJson)
          .toList(),
    );
  }
}

/// Composite 8-step order workflow projection (`OrderWorkflowView`).
class OrderWorkflowModel {
  const OrderWorkflowModel({
    required this.order,
    required this.depositRequired,
    required this.depositCollected,
    required this.depositRefunded,
    required this.depositStatus,
    required this.additionalChargeSubtotal,
    required this.additionalChargeTax,
    required this.additionalChargeTotal,
    required this.additionalChargePaid,
    required this.additionalChargeRefunded,
    required this.additionalChargeRemaining,
    this.requestedProductId,
    this.requestedProductName,
    required this.stagePayments,
    required this.surveyReports,
    required this.installationReports,
  });

  final OrderModel order;
  final double depositRequired;
  final double depositCollected;
  final double depositRefunded;
  final String depositStatus;
  final double additionalChargeSubtotal;
  final double additionalChargeTax;
  final double additionalChargeTotal;
  final double additionalChargePaid;
  final double additionalChargeRefunded;
  final double additionalChargeRemaining;
  final int? requestedProductId;
  final String? requestedProductName;
  final List<OrderStagePaymentModel> stagePayments;
  final List<SurveyReportModel> surveyReports;
  final List<InstallationReportModel> installationReports;

  String get code => order.code;
  String get status => order.status;
  String get customerName => order.customerName;
  String get customerCode => order.customerCode;
  String get customerPhone => order.customerPhone;
  String get cityCode => order.cityCode;
  String get address => order.address;
  ServiceType get serviceType => order.type;
  String get planName => order.planName;
  int get connectionCount => order.connectionCount;
  bool get hasNexusLandline => order.hasNexusLandline;
  String? get accountId => order.accountId;
  String? get activatedAt => order.activatedAt;

  SurveyReportModel? get latestSurvey =>
      surveyReports.isEmpty ? null : surveyReports.last;

  InstallationReportModel? get latestInstallation =>
      installationReports.isEmpty ? null : installationReports.last;

  OrderStagePaymentModel? get pendingStage1Payment => stagePayments
      .where((p) => p.stage == 'InitialDeposit' && p.status == 'PendingBilling')
      .lastOrNull;

  OrderStagePaymentModel? get pendingStage2Payment => stagePayments
      .where(
        (p) =>
            p.stage == 'InstallationAdjustment' && p.status == 'PendingBilling',
      )
      .lastOrNull;

  OrderStagePaymentModel? get latestRejectedStage1 => stagePayments
      .where((p) => p.stage == 'InitialDeposit' && p.status == 'Rejected')
      .lastOrNull;

  OrderStagePaymentModel? get latestRejectedStage2 => stagePayments
      .where(
        (p) => p.stage == 'InstallationAdjustment' && p.status == 'Rejected',
      )
      .lastOrNull;

  factory OrderWorkflowModel.fromJson(Map<String, dynamic> json) {
    return OrderWorkflowModel(
      order: NexusJsonMappers.orderFromJson(_asJsonMap(json['order'])),
      depositRequired: _asDouble(json['depositRequired']),
      depositCollected: _asDouble(json['depositCollected']),
      depositRefunded: _asDouble(json['depositRefunded']),
      depositStatus: json['depositStatus']?.toString() ?? 'Uncollected',
      additionalChargeSubtotal: _asDouble(json['additionalChargeSubtotal']),
      additionalChargeTax: _asDouble(json['additionalChargeTax']),
      additionalChargeTotal: _asDouble(json['additionalChargeTotal']),
      additionalChargePaid: _asDouble(json['additionalChargePaid']),
      additionalChargeRefunded: _asDouble(json['additionalChargeRefunded']),
      additionalChargeRemaining: _asDouble(json['additionalChargeRemaining']),
      requestedProductId: _asNullableInt(json['requestedProductId']),
      requestedProductName: _asNullableString(json['requestedProductName']),
      stagePayments: _asJsonList(json['stagePayments'])
          .map(OrderStagePaymentModel.fromJson)
          .toList(),
      surveyReports: _asJsonList(json['surveyReports'])
          .map(SurveyReportModel.fromJson)
          .toList(),
      installationReports: _asJsonList(json['installationReports'])
          .map(InstallationReportModel.fromJson)
          .toList(),
    );
  }
}

/// One-time customer portal login credentials returned on provision or reset (`CustomerPortalLoginView`).
class CustomerPortalLoginModel {
  const CustomerPortalLoginModel({
    required this.customerId,
    required this.customerCode,
    required this.username,
    required this.temporaryPassword,
  });

  final int customerId;
  final String customerCode;
  final String username;
  final String temporaryPassword;

  factory CustomerPortalLoginModel.fromJson(Map<String, dynamic> json) {
    return CustomerPortalLoginModel(
      customerId: _asInt(json['customerId']),
      customerCode: json['customerCode']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      temporaryPassword: json['temporaryPassword']?.toString() ?? '',
    );
  }
}

/// Authenticated customer self-service profile (`CustomerProfileView`).
class CustomerProfileModel {
  const CustomerProfileModel({
    required this.id,
    required this.code,
    required this.name,
    required this.phone,
    required this.address,
    required this.cityCode,
    this.taxId,
    this.email,
    this.contactPerson,
    this.customerType,
    required this.status,
    required this.username,
    required this.active,
  });

  final int id;
  final String code;
  final String name;
  final String phone;
  final String address;
  final String cityCode;
  final String? taxId;
  final String? email;
  final String? contactPerson;
  final String? customerType;
  final String status;
  final String username;
  final bool active;

  factory CustomerProfileModel.fromJson(Map<String, dynamic> json) {
    return CustomerProfileModel(
      id: _asInt(json['id']),
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      cityCode: json['cityCode']?.toString() ?? '',
      taxId: _asNullableString(json['taxId']),
      email: _asNullableString(json['email']),
      contactPerson: _asNullableString(json['contactPerson']),
      customerType: _asNullableString(json['customerType']),
      status: json['status']?.toString() ?? 'ACTIVE',
      username: json['username']?.toString() ?? '',
      active: _asBool(json['active'], true),
    );
  }
}

/// Customer feedback entry (`FeedbackView` / `CreatedFeedback`).
class OrderFeedbackItem {
  const OrderFeedbackItem({
    this.id,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  final int? id;
  final int rating;
  final String comment;
  final String createdAt;

  factory OrderFeedbackItem.fromJson(Map<String, dynamic> json) {
    return OrderFeedbackItem(
      id: _asNullableInt(json['id']),
      rating: _asInt(json['rating'], 5),
      comment: json['comment']?.toString() ?? '',
      createdAt: formatUtcLabel(json['createdAt']?.toString()),
    );
  }
}

/// Detailed order view (`OrderDetailView`) combining order summary, timeline, and feedback.
class OrderDetailModel {
  const OrderDetailModel({
    required this.order,
    required this.history,
    required this.feedback,
    this.workflow,
  });

  final OrderModel order;
  final List<OrderTimelineEntry> history;
  final List<OrderFeedbackItem> feedback;
  final OrderWorkflowModel? workflow;

  factory OrderDetailModel.fromJson(Map<String, dynamic> json) {
    final historyList = _asJsonList(json['history'])
        .map(NexusJsonMappers.timelineFromJson)
        .toList();
    final feedbackList = _asJsonList(json['feedback'])
        .map(OrderFeedbackItem.fromJson)
        .toList();
    final rawOrder = NexusJsonMappers.orderFromJson(
      _asJsonMap(json['order']),
      timelineOverride: historyList,
      feedbackOverride: feedbackList,
    );
    return OrderDetailModel(
      order: rawOrder,
      history: historyList,
      feedback: feedbackList,
    );
  }
}

/// Persisted in-app notification item scoped to a role (or a specific Customer account).
class RoleNotificationModel {
  const RoleNotificationModel({
    required this.id,
    required this.role,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
    this.route,
    this.orderCode,
  });

  final String id;
  final String role;
  final String title;
  final String body;
  final String createdAt;
  final bool isRead;
  final String? route;
  final String? orderCode;

  bool matchesRole(NexusRole expected) =>
      role.trim().toLowerCase() == expected.shortLabel.toLowerCase();

  RoleNotificationModel copyWith({bool? isRead}) => RoleNotificationModel(
        id: id,
        role: role,
        title: title,
        body: body,
        createdAt: createdAt,
        isRead: isRead ?? this.isRead,
        route: route,
        orderCode: orderCode,
      );
}

/// Response wrapper for `GET /api/notifications`.
class NotificationFeedModel {
  const NotificationFeedModel({
    required this.items,
    required this.unreadCount,
  });

  static const empty = NotificationFeedModel(items: [], unreadCount: 0);

  final List<RoleNotificationModel> items;
  final int unreadCount;
}

/// JSON mappers aligning C# backend DTOs to existing UI model classes.
abstract final class NexusJsonMappers {
  static CityModel cityFromJson(Map<String, dynamic> json) => CityModel(
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
      );

  static ServicePlanModel servicePlanFromJson(Map<String, dynamic> json) =>
      ServicePlanModel(
        id: _asInt(json['id']),
        name: json['name']?.toString() ?? '',
        type: ServiceType.fromApi(json['type']?.toString() ?? 'B'),
        description: json['description']?.toString() ?? '',
        price: _asDouble(json['price']),
        validityMonths: _asInt(json['validityMonths'], 1),
        speedKbps: _asNullableInt(json['speedKbps']),
        hoursAllowance: _asNullableInt(json['hoursAllowance']),
        localCallRate: _asDouble(json['localCallRate']),
        stdCallRate: _asDouble(json['stdCallRate']),
        mobileMsgRate: _asDouble(json['mobileMsgRate']),
        active: _asBool(json['active'], true),
      );

  static CustomerModel customerFromJson(Map<String, dynamic> json) =>
      CustomerModel(
        id: _asInt(json['id']),
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        address: json['address']?.toString() ?? '',
        cityCode: json['cityCode']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        customerType: json['customerType']?.toString() ?? 'Individual',
        status: json['status']?.toString() ?? 'ACTIVE',
        taxId: _asNullableString(json['taxId']),
        contactPerson: _asNullableString(json['contactPerson']),
        portalUsername: _asNullableString(json['portalUsername']),
        portalPasswordChangedByUser:
            _asBool(json['portalPasswordChangedByUser']),
        temporaryPassword: _asNullableString(json['temporaryPassword']),
      );

  static ServiceRequestModel serviceRequestFromJson(Map<String, dynamic> json) =>
      ServiceRequestModel(
        id: _asInt(json['id']),
        customerId: _asInt(json['customerId']),
        customerName: json['customerName']?.toString() ?? '',
        customerPhone: json['customerPhone']?.toString() ?? '',
        planId: _asInt(json['planId']),
        planName: json['planName']?.toString() ?? '',
        type: ServiceType.fromApi(json['type']?.toString() ?? 'B'),
        cityCode: json['cityCode']?.toString() ?? '',
        address: json['address']?.toString() ?? '',
        hasNexusLandline: _asBool(json['hasNexusLandline']),
        price: _asDouble(json['price']),
        connectionCount: _asInt(json['connectionCount'], 1),
        createdAt: formatUtcLabel(json['createdAt']?.toString()),
        requestedProductId: _asNullableInt(json['requestedProductId']),
        requestedProductName: _asNullableString(json['requestedProductName']),
      );

  static OrderTimelineEntry timelineFromJson(Map<String, dynamic> json) =>
      OrderTimelineEntry(
        status: json['status']?.toString() ?? 'Pending',
        at: formatUtcLabel(json['at']?.toString()),
        actor: json['actor']?.toString() ?? '',
        note: json['note']?.toString() ?? '',
        distanceOk: _asNullableBool(json['distanceOk']),
        serverAvailable: _asNullableBool(json['serverAvailable']),
        landlineFeasible: _asNullableBool(json['landlineFeasible']),
      );

  static OrderModel orderFromJson(
    Map<String, dynamic> json, {
    List<OrderTimelineEntry>? timelineOverride,
    List<OrderFeedbackItem>? feedbackOverride,
  }) {
    final req = _asJsonMap(json['request']);
    final dep = json['deposit'] is Map ? _asJsonMap(json['deposit']) : null;
    final customerId = _asInt(req['customerId']);
    final count = _asInt(req['connectionCount'], 1);
    final type = ServiceType.fromApi(
      req['type']?.toString() ??
          json['serviceType']?.toString() ??
          json['type']?.toString() ??
          'B',
    );
    final firstFeedback =
        (feedbackOverride != null && feedbackOverride.isNotEmpty)
            ? feedbackOverride.first
            : null;
    return OrderModel(
      code: json['code']?.toString() ?? '',
      requestId: _asInt(json['requestId']),
      status: json['status']?.toString() ?? 'Pending',
      customerName:
          req['customerName']?.toString() ?? json['customerName']?.toString() ?? '',
      customerCode: 'CUS-${customerId.toString().padLeft(6, '0')}',
      customerPhone:
          req['customerPhone']?.toString() ?? json['customerPhone']?.toString() ?? '',
      cityCode: req['cityCode']?.toString() ?? '',
      address: req['address']?.toString() ?? '',
      planName: req['planName']?.toString() ?? '',
      type: type,
      connectionCount: count,
      snapshotPrice: _asDouble(req['price']),
      hasNexusLandline: _asBool(req['hasNexusLandline']),
      createdAt: formatUtcLabel(json['createdAt']?.toString()),
      depositStatus: dep?['status']?.toString() ?? 'Uncollected',
      depositCollected: _asDouble(dep?['collectedAmount']),
      depositRequired: _asDouble(dep?['requiredAmount']),
      bulkDiscountPercent: dep != null
          ? _asInt(dep['discountPercent'])
          : bulkDepositDiscountPercent(count),
      timeline: timelineOverride ?? const [],
      accountId: _asNullableString(json['accountId']),
      activatedAt: _formatOptionalUtcLabel(json['activatedAt']),
      assignedProductId: _asNullableInt(json['assignedProductId']),
      additionalChargeTotal: _asDouble(json['additionalChargeTotal']),
      additionalChargePaid: _asDouble(json['additionalChargePaid']),
      hasPendingStage2Payment: _asBool(json['hasPendingStage2Payment']),
      hasFeedback: _asBool(json['hasFeedback']) || firstFeedback != null,
      requestedProductId: _asNullableInt(req['requestedProductId']),
      requestedProductName: _asNullableString(req['requestedProductName']),
      feedbackRating: firstFeedback?.rating,
      feedbackComment: firstFeedback?.comment,
    );
  }

  static InvoiceModel invoiceFromJson(Map<String, dynamic> json) {
    final start = formatUtcLabel(json['billingPeriodStart']?.toString());
    final end = formatUtcLabel(json['billingPeriodEnd']?.toString());
    final shortStart = start.length >= 10 ? start.substring(0, 10) : start;
    final shortEnd = end.length >= 10 ? end.substring(0, 10) : end;
    return InvoiceModel(
      id: _asInt(json['id']),
      invoiceNumber: json['invoiceNumber']?.toString() ?? '',
      periodLabel: '$shortStart → $shortEnd',
      rentalAmount: _asDouble(json['rentalAmount']),
      callUsageAmount: _asDouble(json['callUsageAmount']),
      equipmentFee: _asDouble(json['equipmentFee']),
      taxAmount: _asDouble(json['taxAmount']),
      previousDueBalance: _asDouble(json['previousDueBalance']),
      totalAmount: _asDouble(json['totalAmount']),
      paidAmount: _asDouble(json['paidAmount']),
      dueAmount: _asDouble(json['dueAmount']),
      status: json['status']?.toString() ?? 'Unpaid',
      billingPeriodEndIso: _asNullableString(json['billingPeriodEnd']),
      paidAt: _formatOptionalUtcLabel(json['paidAt']),
      dueDate: _formatOptionalUtcLabel(json['dueDate']),
      discountAmount: _asDouble(json['discountAmount']),
      discountPercent: _asInt(json['discountPercent']),
      localMinutes: _asInt(json['localMinutes']),
      stdMinutes: _asInt(json['stdMinutes']),
      mobileMinutes: _asInt(json['mobileMinutes']),
    );
  }

  static PaymentRecordModel paymentRecordFromJson(Map<String, dynamic> json) =>
      PaymentRecordModel(
        id: _asNullableInt(json['id']),
        receiptCode: json['receiptCode']?.toString() ?? '',
        invoiceNumber: json['invoiceNumber']?.toString() ?? '',
        amount: _asDouble(json['amount']),
        paidAt: formatUtcLabel(json['paidAt']?.toString()),
        channel: json['channel']?.toString() ?? 'CityOffice',
        actor: _asNullableString(json['paidByDisplayName']) ??
            _asNullableString(json['paidByUsername']) ??
            '',
        note: json['note']?.toString() ?? '',
        method: json['method']?.toString() ?? 'Cash',
        reference: _asNullableString(json['reference']),
        isReversed: _asBool(json['isReversed']),
        reversalReason: _asNullableString(json['reversalReason']),
      );

  static BillingAccountModel billingAccountFromJson(Map<String, dynamic> json) {
    final accountId = json['accountId']?.toString() ?? '';
    final typeCode = accountId.isNotEmpty ? accountId[0] : 'B';
    final cityCode = accountId.length >= 4 ? accountId.substring(1, 4) : '';
    final invoices = _asJsonList(json['invoices']).map(invoiceFromJson).toList();
    final payments =
        _asJsonList(json['payments']).map(paymentRecordFromJson).toList();

    return BillingAccountModel(
      accountId: accountId,
      orderCode: json['orderId']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? '',
      customerCode: json['customerCode']?.toString() ?? '',
      planName: json['planName']?.toString() ?? '',
      type: ServiceType.fromApi(typeCode),
      cityCode: cityCode,
      connectionCount: _asInt(json['connectionCount'], 1),
      connectionStatus: json['connectionStatus']?.toString() ?? 'Active',
      invoiceStatus: json['status']?.toString() ?? 'NotBilled',
      currentTotal: _asDouble(json['totalAmount'], _asDouble(json['amount'])),
      currentPaid: _asDouble(json['paidAmount']),
      currentDue: _asDouble(json['dueAmount']),
      depositHeld: _asDouble(json['refundAmount']),
      refundStatus: json['refundStatus']?.toString() ?? 'None',
      invoices: invoices,
      payments: payments,
      latestInvoiceId: _asNullableInt(json['invoiceId']),
      latestInvoiceNumber: _asNullableString(json['invoiceNumber']),
      dueDate: _formatOptionalUtcLabel(json['dueDate']),
      paidAt: _formatOptionalUtcLabel(json['paidAt']),
      refundAmount: _asDouble(json['refundAmount']),
      refundedAt: _formatOptionalUtcLabel(json['refundedAt']),
      localMinutes: _asInt(json['localMinutes']),
      stdMinutes: _asInt(json['stdMinutes']),
      mobileMinutes: _asInt(json['mobileMinutes']),
      discountAmount: _asDouble(json['discountAmount']),
      discountPercent: _asInt(json['discountPercent']),
    );
  }

  static DepositTransactionModel depositTransactionFromJson(
    Map<String, dynamic> json,
  ) =>
      DepositTransactionModel(
        id: _asNullableInt(json['id']),
        operationId: _asNullableString(json['operationId']),
        kind: json['kind']?.toString() ?? 'Collection',
        amount: _asDouble(json['amount']),
        reference: json['reference']?.toString() ?? '',
        method: json['method']?.toString() ?? 'Cash',
        actor: _asNullableString(json['actor']),
        at: formatUtcLabel(json['at']?.toString()),
        note: json['note']?.toString() ?? '',
        collectedAfter: _asDouble(json['collectedAfter']),
        refundedAfter: _asDouble(json['refundedAfter']),
        retailShopId: _asNullableInt(json['retailShopId']),
        sourceInvoiceId: _asNullableInt(json['sourceInvoiceId']),
      );

  static DepositLedgerModel depositFromJson(Map<String, dynamic> json) {
    final orderId = json['orderId']?.toString() ?? '';
    final typeCode = orderId.isNotEmpty ? orderId[0] : 'B';
    final type = ServiceType.fromApi(typeCode);
    final grossDeposit = _asDouble(json['grossAmount']);
    final derivedCount = type.standardDeposit > 0
        ? (grossDeposit / type.standardDeposit).round().clamp(1, 10000)
        : 1;
    final txs = _asJsonList(json['transactions']);
    final parsedTransactions = txs.map(depositTransactionFromJson).toList();
    final lastTxAt =
        txs.isNotEmpty ? _formatOptionalUtcLabel(txs.last['at']) : null;
    return DepositLedgerModel(
      orderCode: orderId,
      accountId: _asNullableString(json['accountId']),
      customerName: json['customerName']?.toString() ?? '',
      type: type,
      connectionCount: _asNullableInt(json['connectionCount']) ?? derivedCount,
      orderStatus: json['orderStatus']?.toString() ?? 'Pending',
      grossDeposit: grossDeposit,
      bulkDiscountPercent: _asInt(json['discountPercent']),
      requiredAmount: _asDouble(json['requiredAmount']),
      collectedAmount: _asDouble(json['collectedAmount']),
      refundedAmount: _asDouble(json['refundedAmount']),
      status: json['status']?.toString() ?? 'Uncollected',
      lastUpdated: lastTxAt ?? (json['orderStatus']?.toString() ?? '—'),
      remainingToCollectOverride: _asNullableDouble(json['remainingToCollect']),
      refundableAmountOverride: _asNullableDouble(json['refundableAmount']),
      connectionStatus: _asNullableString(json['connectionStatus']),
      transactions: parsedTransactions,
    );
  }

  static ConnectionModel connectionFromJson(Map<String, dynamic> json) {
    final dep = json['deposit'] is Map ? _asJsonMap(json['deposit']) : null;
    final orderCode = dep?['orderId']?.toString() ??
        _asNullableString(json['orderCode']) ??
        '#${_asInt(json['orderId'])}';
    final type = ServiceType.fromApi(json['type']?.toString() ?? 'B');
    final rawCount = _asNullableInt(json['connectionCount']);
    int derivedCount = 1;
    if (rawCount != null && rawCount > 0) {
      derivedCount = rawCount;
    } else if (dep != null) {
      final grossDeposit = _asDouble(dep['grossAmount']);
      if (grossDeposit > 0 && type.standardDeposit > 0) {
        derivedCount =
            (grossDeposit / type.standardDeposit).round().clamp(1, 10000);
      }
    }
    return ConnectionModel(
      id: _asNullableInt(json['id']),
      accountId: json['accountId']?.toString() ?? '',
      orderCode: orderCode,
      customerName: json['customerName']?.toString() ?? '',
      customerPhone: json['customerPhone']?.toString() ?? '',
      cityCode: json['cityCode']?.toString() ?? '',
      planName: json['planName']?.toString() ?? '',
      type: type,
      status: json['status']?.toString() ?? 'Active',
      activatedAt: formatUtcLabel(json['activatedAt']?.toString()),
      equipmentName: _asNullableString(json['equipmentName']) ?? '',
      connectionCount: derivedCount,
      depositHeld:
          dep != null ? _asDouble(dep['balance']) : _asDouble(json['refundAmount']),
      refundStatus: json['refundStatus']?.toString() ?? 'None',
      suspendReason: _asNullableString(json['suspendReason']),
      suspendedAt: _formatOptionalUtcLabel(json['suspendedAt']),
      terminatedAt: _formatOptionalUtcLabel(json['terminatedAt']),
      isOverdue: _asBool(json['isOverdue']),
      overdueAmount: _asDouble(json['overdueAmount']),
    );
  }

  static EquipmentModel equipmentFromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString() ?? '';
    final lower = name.toLowerCase();
    final inferredType = lower.contains('dial') || lower.contains('vdsl')
        ? ServiceType.dialUp
        : (lower.contains('handset') ||
                lower.contains('landline') ||
                lower.contains('voice'))
            ? ServiceType.landline
            : ServiceType.broadband;
    return EquipmentModel(
      id: _asInt(json['id']),
      name: name,
      description: json['description']?.toString() ?? '',
      quantityInStock: _asInt(json['quantityInStock']),
      replacementPrice: _asDouble(json['replacementPrice']),
      allocatedCount: _asInt(json['allocatedCount']),
      serviceType: json['serviceType'] != null
          ? ServiceType.fromApi(json['serviceType'].toString())
          : inferredType,
      active: _asBool(json['active'], true),
      pendingAllocations: _asInt(json['pendingAllocations']),
    );
  }

  static PlanChangeRequestModel planChangeFromJson(Map<String, dynamic> json) {
    final requestedById = _asNullableInt(json['requestedById']);
    return PlanChangeRequestModel(
      id: _asInt(json['id']),
      accountId: json['accountId']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? '',
      currentPlanName: json['currentPlanName']?.toString() ?? '',
      targetPlanName: json['targetPlanName']?.toString() ?? '',
      type: ServiceType.fromApi(json['serviceType']?.toString() ?? 'B'),
      requestedBy: _asNullableString(json['requestedByName']) ??
          (requestedById != null ? 'User #$requestedById' : 'Customer'),
      requestedAt: formatUtcLabel(json['requestedAt']?.toString()),
      status: json['status']?.toString() ?? 'Pending',
      note: json['note']?.toString() ?? '',
      connectionId: _asNullableInt(json['connectionId']),
      currentPlanId: _asNullableInt(json['currentPlanId']),
      currentPlanPrice: _asNullableDouble(json['currentPlanPrice']),
      targetPlanId: _asNullableInt(json['targetPlanId']),
      targetPlanPrice: _asNullableDouble(json['targetPlanPrice']),
      requestedById: requestedById,
      reviewedById: _asNullableInt(json['reviewedById']),
      reviewedByName: _asNullableString(json['reviewedByName']),
      reviewedAt: _formatOptionalUtcLabel(json['reviewedAt']),
    );
  }

  static StaffAccountModel staffAccountFromJson(Map<String, dynamic> json) {
    final shopId = _asNullableInt(json['retailShopId']);
    return StaffAccountModel(
      id: _asInt(json['id']),
      username: json['username']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      shopName: _asNullableString(json['shopName']) ??
          (shopId != null ? 'Shop #$shopId' : 'HQ / Central'),
      active: _asBool(json['active'], true),
      retailShopId: shopId,
      customerId: _asNullableInt(json['customerId']),
    );
  }

  static RoleNotificationModel notificationFromJson(Map<String, dynamic> json) {
    return RoleNotificationModel(
      id: json['id']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      isRead: _asBool(json['isRead'], false),
      route: _asNullableString(json['route']),
      orderCode: _asNullableString(json['orderCode']),
    );
  }

  static NotificationFeedModel notificationFeedFromJson(
    Map<String, dynamic> json,
  ) {
    final rawItems = _asJsonList(json['items']);
    final items = rawItems
        .map(notificationFromJson)
        .where((item) => item.id.isNotEmpty && item.title.isNotEmpty)
        .toList();
    final unreadCount = _asInt(
      json['unreadCount'],
      items.where((item) => !item.isRead).length,
    );
    return NotificationFeedModel(
      items: items,
      unreadCount: unreadCount < 0 ? 0 : unreadCount,
    );
  }
}
