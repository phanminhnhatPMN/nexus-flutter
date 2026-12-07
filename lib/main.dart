import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/live_nexus_repository.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/notifications/nexus_push_service.dart';
import 'package:app_nexus_service/core/router/app_router.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  });

  final NexusRepository? repository;
  final String initialLocation;
  final bool enablePushNotifications;

  @override
  State<NexusApp> createState() => _NexusAppState();
}

class _NexusAppState extends State<NexusApp> {
  late final NexusSessionController _controller;
  late final GoRouter _router;
  bool _postSplashPushStarted = false;

  @override
  void initState() {
    super.initState();
    final repo = widget.repository ??
        LiveNexusRepository(
          client: NexusApiClient(
            onUnauthorized: () => _controller.handleUnauthorized(),
          ),
        );
    _controller = NexusSessionController(
      repository: repo,
    );
    _router = createAppRouter(
      _controller,
      initialLocation: widget.initialLocation,
    );
    if (widget.enablePushNotifications) {
      _controller.addListener(_syncPushTopic);
      _router.routerDelegate.addListener(_handleRouterForPush);
      WidgetsBinding.instance.addPostFrameCallback((_) => _handleRouterForPush());
    }
    _controller.restoreSession();
  }

  void _handleRouterForPush() {
    if (!widget.enablePushNotifications || !mounted || _postSplashPushStarted) {
      return;
    }
    final path = _router.routerDelegate.currentConfiguration.uri.path;
    if (path.isNotEmpty && path != '/splash') {
      _postSplashPushStarted = true;
      NexusPushService.instance.attachRouteHandler(_handlePushRoute);
      unawaited(
        NexusPushService.instance.activatePostLaunch(
          initialRole: _controller.role,
        ),
      );
    }
  }

  void _syncPushTopic() {
    unawaited(NexusPushService.instance.syncRoleTopic(_controller.role));
  }

  void _handlePushRoute(String route) {
    if (!mounted) return;
    final requiredRole = requiredRoleForPath(route);
    if (!_controller.isAuthenticated && requiredRole != null) {
      _controller.setPendingDeepLink(route);
      _router.go('/auth/login');
      return;
    }
    _router.go(route);
  }

  @override
  void dispose() {
    if (widget.enablePushNotifications) {
      _router.routerDelegate.removeListener(_handleRouterForPush);
      _controller.removeListener(_syncPushTopic);
      NexusPushService.instance.attachRouteHandler(null);
    }
    _router.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NexusScope(
      controller: _controller,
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
