import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';

/// Maintains the signed-in account's role-scoped notifications, read receipts,
/// and live Server-Sent Events (SSE) subscription with safe reconnect handling.
class NexusNotificationController extends ChangeNotifier {
  NexusNotificationController({
    required this.repository,
    this.onIncoming,
    this.enableLiveStream = true,
    this.maxItems = 50,
  });

  final NexusRepository repository;
  final void Function(RoleNotificationModel item)? onIncoming;
  final bool enableLiveStream;
  final int maxItems;

  static const List<Duration> _reconnectBackoff = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
    Duration(seconds: 30),
  ];

  String? _scopeKey;
  NexusRole _activeRole = NexusRole.public;
  List<RoleNotificationModel> _items = const [];
  int _unreadCount = 0;
  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _error;
  bool _disposed = false;

  int _requestSeq = 0;
  int _streamEpoch = 0;
  int _reconnectAttempt = 0;
  bool _hasOpenedOnce = false;
  bool _needsResync = false;
  bool _streamStoppedForScope = false;

  final Set<String> _seenIds = <String>{};
  final Set<String> _liveIds = <String>{};

  CancelToken? _streamCancelToken;
  StreamSubscription<RoleNotificationModel>? _streamSub;
  Timer? _reconnectTimer;

  List<RoleNotificationModel> get items => _items;
  int get unreadCount => _unreadCount;
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String? get error => _error;
  bool get isActive => _scopeKey != null;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  String? _buildScopeKey(SessionState session) {
    if (!session.isAuthenticated) return null;
    final role = session.nexusRole;
    if (role == NexusRole.public) return null;
    final username = session.username?.trim().toLowerCase() ?? '';
    if (username.isEmpty) return null;
    return '${role.shortLabel}:$username:${session.customerId ?? 0}';
  }

  /// Synchronizes the feed and SSE lifecycle whenever authentication scope changes.
  void syncSession(SessionState session) {
    if (_disposed) return;
    final nextScope = _buildScopeKey(session);
    if (nextScope == _scopeKey) return;

    _teardownStream();
    _requestSeq++;
    _scopeKey = nextScope;
    _activeRole = nextScope == null ? NexusRole.public : session.nexusRole;
    _items = const [];
    _unreadCount = 0;
    _isLoading = false;
    _hasLoaded = false;
    _error = null;
    _seenIds.clear();
    _liveIds.clear();
    _reconnectAttempt = 0;
    _hasOpenedOnce = false;
    _needsResync = false;
    _streamStoppedForScope = false;

    if (nextScope == null) {
      _safeNotify();
      return;
    }

    _safeNotify();
    unawaited(_fetchFeed(nextScope, _activeRole, mergeLive: true));
    if (enableLiveStream) {
      _connectStream(nextScope, _activeRole);
    }
  }

  /// Manually refreshes the notification feed for the active signed-in scope.
  Future<void> refresh() async {
    final scope = _scopeKey;
    if (_disposed || scope == null) return;
    await _fetchFeed(scope, _activeRole, mergeLive: false);
  }

  /// Resyncs notifications and replaces any potentially half-open SSE socket after app resume.
  void handleAppResumed() {
    final scope = _scopeKey;
    if (_disposed || scope == null) return;
    unawaited(_fetchFeed(scope, _activeRole, mergeLive: true));
    if (enableLiveStream && !_streamStoppedForScope) {
      _reconnectAttempt = 0;
      _needsResync = false;
      _connectStream(scope, _activeRole);
    }
  }

  Future<void> _fetchFeed(
    String expectedScope,
    NexusRole expectedRole, {
    required bool mergeLive,
  }) async {
    final seq = ++_requestSeq;
    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      final feed = await repository.listNotifications(limit: maxItems);
      if (_disposed || seq != _requestSeq || _scopeKey != expectedScope) {
        return;
      }

      final scopedItems = feed.items
          .where((item) => item.matchesRole(expectedRole))
          .toList();
      final fetchedIds = scopedItems.map((item) => item.id).toSet();
      for (final id in fetchedIds) {
        _seenIds.add(id);
        _liveIds.remove(id);
      }

      final extraLive = mergeLive
          ? _items
              .where(
                (item) =>
                    !fetchedIds.contains(item.id) && _liveIds.contains(item.id),
              )
              .toList()
          : const <RoleNotificationModel>[];
      final extraUnread = extraLive.where((item) => !item.isRead).length;

      _items = List<RoleNotificationModel>.unmodifiable(
        [...extraLive, ...scopedItems].take(maxItems),
      );
      _unreadCount = feed.unreadCount + extraUnread;
      _hasLoaded = true;
      _isLoading = false;
      _error = null;
      _safeNotify();
    } catch (e) {
      if (_disposed || seq != _requestSeq || _scopeKey != expectedScope) {
        return;
      }
      _isLoading = false;
      _error = e is NexusApiException
          ? e.message
          : 'Unable to load notifications right now.';
      _safeNotify();
    }
  }

  void _connectStream(String expectedScope, NexusRole expectedRole) {
    if (_disposed || _scopeKey != expectedScope) return;
    _teardownStream();

    final epoch = ++_streamEpoch;
    final cancelToken = CancelToken();
    final stream = repository.openNotificationStream(
      cancelToken: cancelToken,
      onOpen: () {
        if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
          return;
        }
        _reconnectAttempt = 0;
        if (!_hasOpenedOnce || _needsResync || _error != null) {
          final shouldResync = (_hasOpenedOnce && _needsResync) || _error != null;
          _hasOpenedOnce = true;
          _needsResync = false;
          if (shouldResync) {
            unawaited(_fetchFeed(expectedScope, expectedRole, mergeLive: true));
          }
        }
      },
    );
    if (stream == null) return;

    _streamCancelToken = cancelToken;
    _streamSub = stream.listen(
      (item) {
        if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
          return;
        }
        if (!item.matchesRole(expectedRole)) return;
        if (!_seenIds.add(item.id)) return;
        if (_items.any((existing) => existing.id == item.id)) return;
        _liveIds.add(item.id);
        _items = List<RoleNotificationModel>.unmodifiable(
          [item, ..._items].take(maxItems),
        );
        if (!item.isRead) {
          _unreadCount++;
        }
        _hasLoaded = true;
        _error = null;
        _safeNotify();
        if (!item.isRead) {
          onIncoming?.call(item);
        }
      },
      onError: (Object error) {
        if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
          return;
        }
        if (error is NexusApiException &&
            (error.statusCode == 401 ||
                error.statusCode == 403 ||
                error.statusCode == 404)) {
          _streamStoppedForScope = true;
          _teardownStream();
          return;
        }
        _scheduleReconnect(expectedScope, expectedRole, epoch);
      },
      onDone: () {
        if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
          return;
        }
        _scheduleReconnect(expectedScope, expectedRole, epoch);
      },
      cancelOnError: true,
    );
  }

  void _scheduleReconnect(
    String expectedScope,
    NexusRole expectedRole,
    int epoch,
  ) {
    if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
      return;
    }
    _needsResync = true;
    _reconnectTimer?.cancel();
    final idx = _reconnectAttempt.clamp(0, _reconnectBackoff.length - 1);
    final delay = _reconnectBackoff[idx];
    if (_reconnectAttempt < _reconnectBackoff.length - 1) {
      _reconnectAttempt++;
    }
    _reconnectTimer = Timer(delay, () {
      if (_disposed || epoch != _streamEpoch || _scopeKey != expectedScope) {
        return;
      }
      _connectStream(expectedScope, expectedRole);
    });
  }

  void _teardownStream() {
    _streamEpoch++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    final token = _streamCancelToken;
    _streamCancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('Notification scope closed');
    }
    final sub = _streamSub;
    _streamSub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  /// Optimistically marks a single notification as read for the signed-in user.
  Future<void> markRead(RoleNotificationModel item) async {
    final scope = _scopeKey;
    final role = _activeRole;
    if (_disposed || scope == null || item.isRead) return;

    var decremented = false;
    _items = List<RoleNotificationModel>.unmodifiable(
      _items.map((existing) {
        if (existing.id == item.id && !existing.isRead) {
          decremented = true;
          return existing.copyWith(isRead: true);
        }
        return existing;
      }),
    );
    if (decremented && _unreadCount > 0) {
      _unreadCount--;
    }
    _safeNotify();

    try {
      await repository.markNotificationRead(item.id);
    } catch (_) {
      if (!_disposed && _scopeKey == scope) {
        await _fetchFeed(scope, role, mergeLive: false);
      }
    }
  }

  /// Optimistically marks all visible notifications as read for the signed-in user.
  Future<void> markAllRead() async {
    final scope = _scopeKey;
    final role = _activeRole;
    if (_disposed || scope == null || _unreadCount == 0) return;

    _items = List<RoleNotificationModel>.unmodifiable(
      _items.map((item) => item.isRead ? item : item.copyWith(isRead: true)),
    );
    _unreadCount = 0;
    _safeNotify();

    try {
      await repository.markAllNotificationsRead();
    } catch (_) {
      if (!_disposed && _scopeKey == scope) {
        await _fetchFeed(scope, role, mergeLive: false);
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _teardownStream();
    super.dispose();
  }
}
