import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/state/nexus_notification_controller.dart';

/// Shared application state managing authentication session, role, and data refresh version.
class NexusSessionController extends ChangeNotifier {
  NexusSessionController({
    required this.repository,
    SessionState? initialSession,
    this.onBeforeLogout,
  }) : _session = initialSession ?? SessionState.anonymous;

  final NexusRepository repository;
  Future<void> Function()? onBeforeLogout;
  SessionState _session;
  bool _busy = false;
  bool _restoringSession = false;
  bool _awaitingInteractiveAuthRoute = false;
  int _dataVersion = 0;
  int _authEpoch = 0;
  bool _disposed = false;
  String? _pendingDeepLink;

  SessionState get session => _session;
  NexusRole get role => _session.nexusRole;
  bool get isAuthenticated => _session.isAuthenticated;
  bool get isBusy => _busy;
  bool get isRestoringSession => _restoringSession;
  bool get isAwaitingInteractiveAuthRoute => _awaitingInteractiveAuthRoute;
  int get dataVersion => _dataVersion;
  String? get pendingDeepLink => _pendingDeepLink;

  void setPendingDeepLink(String? route) {
    _pendingDeepLink = (route == null || route.trim().isEmpty)
        ? null
        : route.trim();
  }

  void clearPendingDeepLink() {
    _pendingDeepLink = null;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void notifyDataChanged() {
    _dataVersion++;
    _safeNotify();
  }

  void updateDisplayName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !_session.isAuthenticated) return;
    if (_session.displayName == trimmed) return;
    _session = SessionState(
      csrfToken: _session.csrfToken,
      username: _session.username,
      displayName: trimmed,
      role: _session.role,
      customerId: _session.customerId,
      customerCode: _session.customerCode,
    );
    _safeNotify();
  }

  void handleUnauthorized() {
    if (_disposed || !_session.isAuthenticated) return;
    _authEpoch++;
    _pendingDeepLink = null;
    _session = SessionState.anonymous;
    _dataVersion++;
    _safeNotify();
  }

  /// Restores the server cookie session if reachable; ignores offline startup errors.
  Future<void> restoreSession() async {
    final startEpoch = _authEpoch;
    _restoringSession = true;
    try {
      final fetched = await repository.fetchSession();
      if (_disposed || _busy || startEpoch != _authEpoch) return;
      _session = fetched;
    } catch (_) {
      // Keep anonymous fallback when server is offline or unreachable on launch.
    } finally {
      _restoringSession = false;
      _safeNotify();
    }
  }

  Future<SessionState> refreshSession() async {
    final startEpoch = _authEpoch;
    final fetched = await repository.fetchSession();
    if (_disposed || startEpoch != _authEpoch) return _session;
    _session = fetched;
    _safeNotify();
    return _session;
  }

  Future<SessionState> login(String username, String password) async {
    _authEpoch++;
    _busy = true;
    _safeNotify();
    try {
      _session = await repository.login(username, password);
      _dataVersion++;
      _awaitingInteractiveAuthRoute = _session.isAuthenticated;
      return _session;
    } finally {
      _busy = false;
      _safeNotify();
      if (_awaitingInteractiveAuthRoute) {
        scheduleMicrotask(() {
          if (_disposed || !_awaitingInteractiveAuthRoute) return;
          _awaitingInteractiveAuthRoute = false;
          _safeNotify();
        });
      }
    }
  }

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
    _authEpoch++;
    _busy = true;
    _safeNotify();
    try {
      _session = await repository.registerCustomer(
        name: name,
        phone: phone,
        address: address,
        cityCode: cityCode,
        username: username,
        password: password,
        email: email,
        contactPerson: contactPerson,
        taxId: taxId,
        customerType: customerType,
      );
      _dataVersion++;
      _awaitingInteractiveAuthRoute = _session.isAuthenticated;
      return _session;
    } finally {
      _busy = false;
      _safeNotify();
      if (_awaitingInteractiveAuthRoute) {
        scheduleMicrotask(() {
          if (_disposed || !_awaitingInteractiveAuthRoute) return;
          _awaitingInteractiveAuthRoute = false;
          _safeNotify();
        });
      }
    }
  }

  Future<void> logout() async {
    _authEpoch++;
    _pendingDeepLink = null;
    _awaitingInteractiveAuthRoute = false;
    _busy = true;
    _safeNotify();
    try {
      final beforeLogout = onBeforeLogout;
      if (beforeLogout != null) {
        try {
          await beforeLogout();
        } catch (_) {
          // Pre-logout cleanup (e.g., push token unregister) is best-effort.
        }
      }
      await repository.logout();
    } catch (_) {
      // Always clear local session even if server logout request fails.
    } finally {
      _session = SessionState.anonymous;
      _busy = false;
      _dataVersion++;
      _safeNotify();
    }
  }
}

/// Inherited scope exposing [NexusSessionController] and [NexusNotificationController].
class NexusScope extends InheritedNotifier<NexusSessionController> {
  const NexusScope({
    super.key,
    required NexusSessionController controller,
    required this.notifications,
    required super.child,
  }) : super(notifier: controller);

  final NexusNotificationController notifications;

  static NexusSessionController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<NexusScope>();
    assert(scope != null && scope.notifier != null,
        'NexusScope not found in widget tree.');
    return scope!.notifier!;
  }

  static NexusSessionController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<NexusScope>();
    assert(scope != null && scope.notifier != null,
        'NexusScope not found in widget tree.');
    return scope!.notifier!;
  }

  static NexusNotificationController notificationsOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<NexusScope>();
    assert(scope != null, 'NexusScope not found in widget tree.');
    return scope!.notifications;
  }
}
