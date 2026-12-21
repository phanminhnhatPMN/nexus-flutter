import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/data/nexus_repository.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';

/// Synchronizes the device's FCM registration token with the authenticated
/// Nexus user session and cleans it up on sign-out.
class NexusPushTokenCoordinator {
  NexusPushTokenCoordinator({
    required this.repository,
    required this.tokenListenable,
    this.platform = 'android',
  }) {
    tokenListenable.addListener(_onTokenChanged);
  }

  final NexusRepository repository;
  final ValueListenable<String?> tokenListenable;
  final String platform;

  SessionState _lastSession = SessionState.anonymous;
  String? _lastRegisteredKey;
  String? _lastRegisteredToken;
  String? _inFlightKey;
  bool _disposed = false;
  Future<void> _syncQueue = Future<void>.value();

  String? _buildRegistrationKey(SessionState session, String? rawToken) {
    if (!session.isAuthenticated || session.nexusRole == NexusRole.public) {
      return null;
    }
    final token = rawToken?.trim();
    if (token == null || token.isEmpty) {
      return null;
    }
    return '${session.role}:${session.username ?? ''}:${session.customerId ?? ''}:$token';
  }

  void _onTokenChanged() {
    syncSession(_lastSession);
  }

  /// Registers the active device token whenever the authenticated actor or
  /// token changes, deduplicating redundant state notifications (`dataVersion++`).
  void syncSession(SessionState session) {
    if (_disposed) return;
    _lastSession = session;

    final token = tokenListenable.value?.trim();
    final key = _buildRegistrationKey(session, token);
    if (key == null || token == null) {
      _lastRegisteredKey = null;
      _lastRegisteredToken = null;
      return;
    }
    if (key == _lastRegisteredKey || key == _inFlightKey) {
      return;
    }

    _inFlightKey = key;
    _syncQueue = _syncQueue.then((_) async {
      try {
        if (_disposed) return;
        final currentKey = _buildRegistrationKey(
          _lastSession,
          tokenListenable.value,
        );
        if (currentKey != key) return;

        await repository.registerPushToken(token, platform: platform);
        if (!_disposed &&
            _buildRegistrationKey(_lastSession, tokenListenable.value) == key) {
          _lastRegisteredKey = key;
          _lastRegisteredToken = token;
        }
      } on NexusApiException catch (e) {
        debugPrint(
          '[NexusPushToken] Token register skipped (${e.statusCode}): ${e.message}',
        );
      } catch (e) {
        debugPrint('[NexusPushToken] Token register skipped: $e');
      } finally {
        if (_inFlightKey == key) {
          _inFlightKey = null;
        }
      }
    });
  }

  /// Clears cached registration state and forces re-registration of the active
  /// device token (e.g., after a server-side password change wipes all tokens).
  Future<void> forceReregister(SessionState session) {
    if (_disposed) return Future<void>.value();
    _lastRegisteredKey = null;
    _lastRegisteredToken = null;
    if (_inFlightKey != null) {
      return _syncQueue.then((_) async {
        if (_disposed) return;
        _lastRegisteredKey = null;
        _lastRegisteredToken = null;
        syncSession(session);
        await _syncQueue;
      });
    }
    syncSession(session);
    return _syncQueue;
  }

  /// Best-effort pre-logout cleanup so signed-out or switched accounts stop
  /// receiving private notifications on this device.
  Future<void> unregisterCurrent() {
    if (_disposed) return Future<void>.value();
    final wasAuthenticated = _lastSession.isAuthenticated &&
        _lastSession.nexusRole != NexusRole.public;
    final fallbackToken = tokenListenable.value?.trim();
    final completer = Completer<void>();

    _syncQueue = _syncQueue.then((_) async {
      try {
        final token = (_lastRegisteredToken ?? fallbackToken)?.trim();
        _lastRegisteredKey = null;
        _lastRegisteredToken = null;
        if (token == null || token.isEmpty || !wasAuthenticated) {
          return;
        }
        await repository.unregisterPushToken(token);
      } on NexusApiException catch (e) {
        debugPrint(
          '[NexusPushToken] Token unregister skipped (${e.statusCode}): ${e.message}',
        );
      } catch (e) {
        debugPrint('[NexusPushToken] Token unregister skipped: $e');
      }
    }).whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });

    return completer.future;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    tokenListenable.removeListener(_onTokenChanged);
  }
}
