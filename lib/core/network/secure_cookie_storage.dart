import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted [Storage] adapter for [PersistCookieJar] backed by Android KeyStore
/// via [FlutterSecureStorage], with graceful in-memory fallback for tests or KeyStore resets.
class SecureCookieStorage implements Storage {
  SecureCookieStorage({
    FlutterSecureStorage? secureStorage,
    this.keyPrefix = 'nexus_cookie_v1_',
  }) : _storage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
            );

  final FlutterSecureStorage _storage;
  final String keyPrefix;
  final Map<String, String> _memoryFallback = <String, String>{};
  bool _useMemoryOnly = false;

  String _scopedKey(String key) => '$keyPrefix$key';

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {
    // No upfront directory setup required; FlutterSecureStorage initializes lazily.
  }

  @override
  Future<String?> read(String key) async {
    if (_useMemoryOnly) return _memoryFallback[key];
    try {
      final value = await _storage.read(key: _scopedKey(key));
      if (value != null) {
        _memoryFallback[key] = value;
      }
      return value;
    } catch (e) {
      debugPrint('[SecureCookieStorage] read fallback ($key): $e');
      _useMemoryOnly = true;
      return _memoryFallback[key];
    }
  }

  @override
  Future<void> write(String key, String value) async {
    _memoryFallback[key] = value;
    if (_useMemoryOnly) return;
    try {
      await _storage.write(key: _scopedKey(key), value: value);
    } catch (e) {
      debugPrint('[SecureCookieStorage] write fallback ($key): $e');
      _useMemoryOnly = true;
    }
  }

  @override
  Future<void> delete(String key) async {
    _memoryFallback.remove(key);
    if (_useMemoryOnly) return;
    try {
      await _storage.delete(key: _scopedKey(key));
    } catch (e) {
      debugPrint('[SecureCookieStorage] delete fallback ($key): $e');
      _useMemoryOnly = true;
    }
  }

  @override
  Future<void> deleteAll(List<String> keys) async {
    for (final key in keys) {
      _memoryFallback.remove(key);
    }
    _memoryFallback.clear();
    if (_useMemoryOnly) return;
    try {
      final all = await _storage.readAll();
      final targetKeys = <String>{
        for (final k in keys) _scopedKey(k),
        _scopedKey('.index'),
        _scopedKey('.domains'),
        for (final existing in all.keys)
          if (existing.startsWith(keyPrefix)) existing,
      };
      for (final fullKey in targetKeys) {
        await _storage.delete(key: fullKey);
      }
    } catch (e) {
      debugPrint('[SecureCookieStorage] deleteAll fallback: $e');
      _useMemoryOnly = true;
    }
  }
}
