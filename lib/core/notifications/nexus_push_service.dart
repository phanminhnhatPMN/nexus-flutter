import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:app_nexus_service/firebase_options.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Top-level background isolate handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> nexusFirebaseBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    debugPrint('[NexusPush] Background message: ${message.messageId}');
    if (message.notification == null) {
      final title = message.data['title']?.toString().trim();
      final body = message.data['body']?.toString().trim();
      if ((title != null && title.isNotEmpty) ||
          (body != null && body.isNotEmpty)) {
        final localNotifications = FlutterLocalNotificationsPlugin();
        await localNotifications.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@drawable/ic_stat_nexus'),
          ),
        );
        final androidPlugin = localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(
          NexusPushService._androidChannel,
        );
        final route = NexusPushService.sanitizeRoute(
          message.data['route']?.toString(),
        );
        await localNotifications.show(
          id: message.hashCode & 0x7fffffff,
          title: (title != null && title.isNotEmpty) ? title : 'Nexus',
          body: body ?? '',
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              NexusPushService.channelId,
              NexusPushService.channelName,
              channelDescription: NexusPushService.channelDescription,
              importance: Importance.high,
              priority: Priority.high,
              icon: '@drawable/ic_stat_nexus',
            ),
          ),
          payload: route,
        );
      }
    }
  } catch (e) {
    debugPrint('[NexusPush] Background handler skipped: $e');
  }
}

/// Manages Firebase Cloud Messaging (FCM) push notifications, Android 13+
/// runtime notification permissions, foreground heads-up banners, deep-link
/// tap routing, and role-based topic subscriptions.
class NexusPushService {
  NexusPushService._();

  static final NexusPushService instance = NexusPushService._();

  static const String channelId = 'nexus_updates';
  static const String channelName = 'Nexus Service Updates';
  static const String channelDescription =
      'Order progress, billing alerts, and technician updates.';
  static const String allTopic = 'nexus_all';

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
    channelId,
    channelName,
    description: channelDescription,
    importance: Importance.high,
  );

  static const List<String> _allowedRoutePrefixes = <String>[
    '/customer/',
    '/retail/',
    '/technical/',
    '/techlead/',
    '/billing/',
    '/admin/',
  ];

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final ValueNotifier<String?> tokenNotifier = ValueNotifier<String?>(null);

  bool _initialized = false;
  bool _activated = false;
  bool _available = false;
  bool _initialMessageChecked = false;
  String? _subscribedRoleTopic;
  NexusRole _desiredRole = NexusRole.public;
  Future<void> _topicQueue = Future<void>.value();
  String? _pendingRoute;
  void Function(String route)? _onOpenRoute;
  void Function(RemoteMessage message)? _onForegroundMessage;
  bool Function()? _shouldSuppressForegroundBanner;

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;

  String? get currentToken => tokenNotifier.value;
  bool get isAvailable => _available;
  String? get pendingRoute => _pendingRoute;

  /// Resolves the FCM role topic for [role] (`null` for public/customer).
  @visibleForTesting
  static String? roleTopicFor(NexusRole role) {
    if (role == NexusRole.public || role == NexusRole.customer) {
      return null;
    }
    return 'nexus_role_${role.name.toLowerCase()}';
  }

  /// Validates that an incoming push deep-link route targets a known in-app section.
  @visibleForTesting
  static String? sanitizeRoute(String? route) {
    if (route == null) return null;
    final trimmed = route.trim();
    if (trimmed.isEmpty ||
        !trimmed.startsWith('/') ||
        trimmed.startsWith('//') ||
        trimmed.contains(r'\')) {
      return null;
    }
    final rawPath = trimmed.split(RegExp(r'[?#]')).first;
    try {
      for (final segment in rawPath.split('/')) {
        final decoded = Uri.decodeComponent(segment).trim();
        if (decoded == '.' ||
            decoded == '..' ||
            decoded.contains('/') ||
            decoded.contains(r'\')) {
          return null;
        }
      }
    } catch (_) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.hasScheme || uri.hasAuthority) {
      return null;
    }
    var normalized = trimmed;
    var normalizedPath = uri.path;
    final lowerPath = normalizedPath.toLowerCase();
    if (lowerPath == '/public' || lowerPath.startsWith('/public/')) {
      return null;
    }
    if (normalizedPath == '/customer/billing' ||
        normalizedPath.startsWith('/customer/billing/')) {
      normalizedPath =
          '/customer/bills${normalizedPath.substring('/customer/billing'.length)}';
      normalized = uri.replace(path: normalizedPath).toString();
    }
    for (final prefix in _allowedRoutePrefixes) {
      if (normalizedPath.startsWith(prefix)) return normalized;
    }
    return null;
  }

  /// Fast pre-`runApp` setup: initializes Firebase Core, background handler,
  /// Android notification channel, launch-tap detection, and message streams
  /// without triggering runtime permission prompts.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      FirebaseMessaging.onBackgroundMessage(nexusFirebaseBackgroundHandler);

      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_nexus'),
        ),
        onDidReceiveNotificationResponse: _handleLocalNotificationTap,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(_androidChannel);

      final messaging = FirebaseMessaging.instance;
      // ignore: deprecated_member_use
      _tokenRefreshSub = messaging.onTokenRefresh.listen(_updateToken);
      _foregroundSub =
          FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      _openedAppSub =
          FirebaseMessaging.onMessageOpenedApp.listen(_handleRemoteMessageTap);

      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final localRoute = sanitizeRoute(
          launchDetails?.notificationResponse?.payload,
        );
        if (localRoute != null) {
          _dispatchRoute(localRoute);
        }
      }

      _initialMessageChecked = true;
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleRemoteMessageTap(initialMessage);
      }

      _available = true;
    } catch (e) {
      _available = false;
      debugPrint('[NexusPush] Push initialization skipped: $e');
    }
  }

  /// Post-splash setup: requests notification permission once, registers FCM,
  /// and subscribes to broadcast + active role topics.
  Future<void> activatePostLaunch({NexusRole initialRole = NexusRole.public}) async {
    if (!_available || _activated) return;
    _activated = true;
    _desiredRole = initialRole;

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      try {
        // ignore: deprecated_member_use
        final token = await messaging.getToken();
        _updateToken(token);
      } catch (e) {
        debugPrint('[NexusPush] FCM token fetch skipped: $e');
      }

      if (!_initialMessageChecked) {
        _initialMessageChecked = true;
        final initialMessage = await messaging.getInitialMessage();
        if (initialMessage != null) {
          _handleRemoteMessageTap(initialMessage);
        }
      }

      await _subscribeTopicSafe(allTopic);
      await syncRoleTopic(_desiredRole);
    } catch (e) {
      debugPrint('[NexusPush] Post-launch push activation skipped: $e');
    }
  }

  /// Registers a route callback (e.g. `GoRouter.go`) and flushes any launch route.
  void attachRouteHandler(void Function(String route)? handler) {
    _onOpenRoute = handler;
    final pending = _pendingRoute;
    if (handler != null && pending != null) {
      _pendingRoute = null;
      handler(pending);
    }
  }

  /// Registers a foreground FCM listener and optional banner suppression predicate
  /// (e.g. suppress duplicate Android heads-up banners while authenticated SSE toasts are active).
  void attachForegroundHandler({
    void Function(RemoteMessage message)? onMessage,
    bool Function()? shouldSuppressBanner,
  }) {
    _onForegroundMessage = onMessage;
    _shouldSuppressForegroundBanner = shouldSuppressBanner;
  }

  /// Consumes any buffered launch route (e.g. from a cold-launch push tap) without dispatching immediately.
  String? takePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Serializes role-specific FCM topic subscription transitions (`nexus_role_*`)
  /// when signing in, switching roles, or signing out.
  Future<void> syncRoleTopic(NexusRole role) {
    _desiredRole = role;
    if (!_available) return Future<void>.value();
    _topicQueue = _topicQueue.then((_) => _applyDesiredRoleTopic());
    return _topicQueue;
  }

  Future<void> _applyDesiredRoleTopic() async {
    if (!_available) return;
    final targetTopic = roleTopicFor(_desiredRole);
    if (targetTopic == _subscribedRoleTopic) return;

    final previousTopic = _subscribedRoleTopic;
    if (previousTopic != null) {
      final unsubOk = await _unsubscribeTopicSafe(previousTopic);
      if (!unsubOk) return;
      _subscribedRoleTopic = null;
    }
    if (targetTopic != null) {
      final subOk = await _subscribeTopicSafe(targetTopic);
      if (subOk) {
        _subscribedRoleTopic = targetTopic;
      }
    }
  }

  void _updateToken(String? token) {
    if (token == null || token.isEmpty) return;
    tokenNotifier.value = token;
    debugPrint('[NexusPush] FCM Registration ID: $token');
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    _onForegroundMessage?.call(message);
    if (_shouldSuppressForegroundBanner?.call() == true) {
      return;
    }

    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();
    if ((title == null || title.isEmpty) && (body == null || body.isEmpty)) {
      return;
    }

    final route = _extractSafeRoute(message.data);
    try {
      await _localNotifications.show(
        id: message.hashCode & 0x7fffffff,
        title: title ?? 'Nexus',
        body: body ?? '',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannel.id,
            _androidChannel.name,
            channelDescription: _androidChannel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@drawable/ic_stat_nexus',
          ),
        ),
        payload: route,
      );
    } catch (e) {
      debugPrint('[NexusPush] Foreground notification failed: $e');
    }
  }

  void _handleRemoteMessageTap(RemoteMessage message) {
    final route = _extractSafeRoute(message.data);
    if (route != null) {
      _dispatchRoute(route);
    }
  }

  void _handleLocalNotificationTap(NotificationResponse response) {
    final route = sanitizeRoute(response.payload);
    if (route != null) {
      _dispatchRoute(route);
    }
  }

  void _dispatchRoute(String route) {
    final handler = _onOpenRoute;
    if (handler != null) {
      handler(route);
    } else {
      _pendingRoute = route;
    }
  }

  String? _extractSafeRoute(Map<String, dynamic> data) =>
      sanitizeRoute(data['route']?.toString());

  Future<bool> _subscribeTopicSafe(String topic) async {
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      debugPrint('[NexusPush] Subscribed topic: $topic');
      return true;
    } catch (e) {
      debugPrint('[NexusPush] Subscribe $topic skipped: $e');
      return false;
    }
  }

  Future<bool> _unsubscribeTopicSafe(String topic) async {
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      debugPrint('[NexusPush] Unsubscribed topic: $topic');
      return true;
    } catch (e) {
      debugPrint('[NexusPush] Unsubscribe $topic skipped: $e');
      return false;
    }
  }

  Future<void> dispose() async {
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    await _tokenRefreshSub?.cancel();
    _foregroundSub = null;
    _openedAppSub = null;
    _tokenRefreshSub = null;
    _onOpenRoute = null;
    _onForegroundMessage = null;
    _shouldSuppressForegroundBanner = null;
    _initialized = false;
    _activated = false;
    _available = false;
    _initialMessageChecked = false;
    _subscribedRoleTopic = null;
    _desiredRole = NexusRole.public;
    _pendingRoute = null;
    _topicQueue = Future<void>.value();
    tokenNotifier.value = null;
  }
}
