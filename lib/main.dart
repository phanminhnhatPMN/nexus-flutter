import 'dart:async';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/live_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/network/secure_cookie_storage.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_service.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_token_coordinator.dart';
import 'package:app_nexus_service/core/router/app_router.dart';
import 'package:app_nexus_service/core/state/nexus_notification_controller.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );
  await NexusPushService.instance.initialize();
  runApp(const NexusApp(enablePushNotifications: true));
}

/// Root application widget for Nexus Service Marketing System (Apple Light Bento UI).
class NexusApp extends StatefulWidget {
  const NexusApp({
    super.key,
    this.repository,
    this.initialLocation = '/splash',
    this.enablePushNotifications = false,
    this.enableNotificationStream = true,
  });

  final NexusRepository? repository;
  final String initialLocation;
  final bool enablePushNotifications;
  final bool enableNotificationStream;

  @override
  State<NexusApp> createState() => _NexusAppState();
}

class _NexusAppState extends State<NexusApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _rootNavigatorKey =
      GlobalKey<NavigatorState>();
  late final NexusSessionController _controller;
  late final NexusNotificationController _notifications;
  late final GoRouter _router;
  NexusPushTokenCoordinator? _pushTokenCoordinator;
  bool _postSplashPushStarted = false;
  NexusRole? _lastSyncedRole;
  String? _deferredPushRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final repo = widget.repository ??
        LiveNexusRepository(
          client: NexusApiClient(
            cookieJar: PersistCookieJar(
              persistSession: true,
              ignoreExpires: false,
              storage: SecureCookieStorage(),
            ),
            onUnauthorized: () => _controller.handleUnauthorized(),
          ),
        );
    _controller = NexusSessionController(
      repository: repo,
    );
    _notifications = NexusNotificationController(
      repository: repo,
      enableLiveStream: widget.enableNotificationStream,
      onIncoming: _handleIncomingNotification,
    );
    _router = createAppRouter(
      _controller,
      initialLocation: widget.initialLocation,
      navigatorKey: _rootNavigatorKey,
    );
    _controller.addListener(_onSessionChanged);
    _notifications.syncSession(_controller.session);
    if (widget.enablePushNotifications) {
      final launchPushRoute = NexusPushService.instance.takePendingRoute();
      if (launchPushRoute != null) {
        _controller.setPendingDeepLink(launchPushRoute);
      }
      NexusPushService.instance.attachForegroundHandler(
        shouldSuppressBanner: () => _controller.isAuthenticated,
        onMessage: (_) {
          if (!mounted || !_controller.isAuthenticated) return;
          unawaited(_notifications.refresh());
          _controller.notifyDataChanged();
        },
      );
      _pushTokenCoordinator = NexusPushTokenCoordinator(
        repository: repo,
        tokenListenable: NexusPushService.instance.tokenNotifier,
      );
      _controller.onBeforeLogout = _pushTokenCoordinator!.unregisterCurrent;
      _controller.onAfterPasswordChanged =
          _pushTokenCoordinator!.forceReregister;
      _pushTokenCoordinator!.syncSession(_controller.session);
      _router.routerDelegate.addListener(_handleRouterForPush);
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleRouterForPush());
    }
    _controller.restoreSession();
  }

  void _handleRouterForPush() {
    if (!widget.enablePushNotifications || !mounted || _postSplashPushStarted) {
      return;
    }
    if (_controller.isRestoringSession) {
      return;
    }
    final path = _router.routerDelegate.currentConfiguration.uri.path;
    if (path.isNotEmpty && path != '/splash') {
      _postSplashPushStarted = true;
      _lastSyncedRole = _controller.role;
      NexusPushService.instance.attachRouteHandler(_handlePushRoute);
      unawaited(
        NexusPushService.instance.activatePostLaunch(
          initialRole: _controller.role,
        ),
      );
      _pushTokenCoordinator?.syncSession(_controller.session);
    }
  }

  void _onSessionChanged() {
    _notifications.syncSession(_controller.session);
    if (!widget.enablePushNotifications) return;
    _pushTokenCoordinator?.syncSession(_controller.session);
    if (!_postSplashPushStarted) {
      _handleRouterForPush();
    } else {
      _syncPushTopic();
    }
    final deferred = _deferredPushRoute;
    if (deferred != null &&
        !_controller.isRestoringSession &&
        !_controller.isBusy) {
      _deferredPushRoute = null;
      _handlePushRoute(deferred);
    }
  }

  void _handleIncomingNotification(RoleNotificationModel item) {
    if (!mounted) return;
    _controller.notifyDataChanged();
    final navState = _rootNavigatorKey.currentState;
    final overlay = navState?.overlay;
    if (overlay == null) return;
    showNexusToast(
      overlay.context,
      '${item.title}: ${item.body}',
      rootOverlay: overlay,
    );
  }

  void _syncPushTopic() {
    final role = _controller.role;
    if (role == _lastSyncedRole) return;
    _lastSyncedRole = role;
    unawaited(NexusPushService.instance.syncRoleTopic(role));
  }

  void _handlePushRoute(String route) {
    if (!mounted) return;
    final requiredRole = requiredRoleForPath(route);
    if (!_controller.isAuthenticated && requiredRole != null) {
      _controller.setPendingDeepLink(route);
      if (_controller.isRestoringSession) {
        _deferredPushRoute = route;
        return;
      }
      _router.go('/auth/login');
      return;
    }
    _router.go(route);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _notifications.handleAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onSessionChanged);
    _controller.onBeforeLogout = null;
    _controller.onAfterPasswordChanged = null;
    _pushTokenCoordinator?.dispose();
    if (widget.enablePushNotifications) {
      _router.routerDelegate.removeListener(_handleRouterForPush);
      NexusPushService.instance.attachRouteHandler(null);
      NexusPushService.instance.attachForegroundHandler();
    }
    _router.dispose();
    _notifications.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NexusScope(
      controller: _controller,
      notifications: _notifications,
      child: MaterialApp.router(
        title: 'Nexus',
        debugShowCheckedModeBanner: false,
        theme: buildNexusLightTheme(),
        themeMode: ThemeMode.light,
        routerConfig: _router,
      ),
    );
  }
}
