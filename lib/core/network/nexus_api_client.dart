import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

const String kDefaultApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:5168',
);

/// Exception thrown by [NexusApiClient] with HTTP status and user-friendly message.
class NexusApiException implements Exception {
  const NexusApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Single parsed Server-Sent Events (SSE) frame.
class SseEvent {
  const SseEvent({
    required this.event,
    required this.data,
  });

  final String event;
  final String data;
}

/// Decodes a UTF-8 SSE byte stream into discrete [SseEvent] frames.
Stream<SseEvent> parseSseByteStream(Stream<List<int>> byteStream) async* {
  String eventName = 'message';
  final dataLines = <String>[];

  await for (final line in byteStream.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (dataLines.isNotEmpty) {
        yield SseEvent(event: eventName, data: dataLines.join('\n'));
        dataLines.clear();
      }
      eventName = 'message';
      continue;
    }
    if (line.startsWith(':')) {
      continue;
    }
    final colonIndex = line.indexOf(':');
    final field = colonIndex == -1 ? line : line.substring(0, colonIndex);
    var value = colonIndex == -1 ? '' : line.substring(colonIndex + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }
    if (field == 'event') {
      eventName = value.trim().isEmpty ? 'message' : value.trim();
    } else if (field == 'data') {
      dataLines.add(value);
    }
  }

  if (dataLines.isNotEmpty) {
    yield SseEvent(event: eventName, data: dataLines.join('\n'));
  }
}

/// Generates a 24-36 char alphanumeric-hyphen operation ID for idempotent mutations.
String generateOperationId([String prefix = 'MOB']) {
  final cleanPrefix = prefix.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '').toUpperCase();
  final safePrefix = cleanPrefix.isEmpty ? 'MOB' : cleanPrefix;
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase();
  final rand = Random();
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final suffix = List.generate(12, (_) => chars[rand.nextInt(chars.length)]).join();
  final combined = '$safePrefix-$ts-$suffix';
  if (combined.length > 36) {
    return combined.substring(0, 36);
  }
  return combined.padRight(24, '0');
}

/// Dio HTTP client with in-memory cookie jar, CSRF synchronization, and ProblemDetails parsing.
class NexusApiClient {
  NexusApiClient({
    String baseUrl = kDefaultApiBaseUrl,
    Dio? dio,
    CookieJar? cookieJar,
    this.onUnauthorized,
  }) : cookieJar = cookieJar ?? CookieJar() {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    _dio = dio ??
        Dio(
          BaseOptions(
            baseUrl: '$trimmed/api',
            connectTimeout: const Duration(seconds: 12),
            sendTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 20),
            headers: const {'Accept': 'application/json'},
          ),
        );
    final hasCookieManager = _dio.interceptors.any((i) => i is CookieManager);
    if (!hasCookieManager) {
      _dio.interceptors.add(CookieManager(this.cookieJar));
    }
  }

  late final Dio _dio;
  final CookieJar cookieJar;
  final void Function()? onUnauthorized;
  String? _csrfToken;
  Future<String>? _csrfFuture;
  int _csrfEpoch = 0;
  int _sessionEpoch = 0;

  String? get csrfToken => _csrfToken;

  void clearCsrfToken() {
    _csrfToken = null;
    _csrfFuture = null;
    _csrfEpoch++;
  }

  void advanceSessionEpoch() {
    _sessionEpoch++;
  }

  bool _isAuthSessionTransitionPath(String path) {
    final lower = path.toLowerCase();
    return lower == '/login' ||
        lower.endsWith('/login') ||
        lower == '/logout' ||
        lower.endsWith('/logout');
  }

  /// Fetches `/api/session` and caches the active antiforgery CSRF token.
  Future<Map<String, dynamic>> fetchSession() async {
    final epoch = _csrfEpoch;
    try {
      final response = await _dio.get<dynamic>('/session');
      final map = _asMap(response.data);
      final token = map['csrfToken']?.toString();
      if (epoch == _csrfEpoch && token != null && token.isNotEmpty) {
        _csrfToken = token;
      }
      return map;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<String> ensureCsrfToken() {
    final current = _csrfToken;
    if (current != null && current.isNotEmpty) {
      return Future.value(current);
    }
    final inFlight = _csrfFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final epoch = _csrfEpoch;
    late final Future<String> future;
    future = () async {
      try {
        final session = await fetchSession();
        final fetched = session['csrfToken']?.toString() ?? '';
        if (fetched.isEmpty) {
          throw const NexusApiException(
            500,
            'Unable to establish a secure session.',
          );
        }
        if (epoch == _csrfEpoch) {
          _csrfToken = fetched;
        }
        return fetched;
      } finally {
        if (identical(_csrfFuture, future)) {
          _csrfFuture = null;
        }
      }
    }();
    _csrfFuture = future;
    return future;
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: _cleanQuery(queryParameters),
        options: Options(extra: {'sessionEpoch': _sessionEpoch}),
      );
      return response.data;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<Uint8List> getBytes(String path) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          extra: {'sessionEpoch': _sessionEpoch},
        ),
      );
      final data = response.data;
      if (data == null || data.isEmpty) {
        throw const NexusApiException(404, 'Evidence image is empty.');
      }
      return Uint8List.fromList(data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Opens an authenticated Server-Sent Events stream using the shared cookie jar.
  Stream<SseEvent> openSseStream(
    String path, {
    required CancelToken cancelToken,
    void Function()? onOpen,
  }) async* {
    try {
      final response = await _dio.get<ResponseBody>(
        path,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration.zero,
          extra: {'sessionEpoch': _sessionEpoch},
          headers: const {
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
          },
        ),
      );
      if (cancelToken.isCancelled) return;
      final body = response.data;
      if (body == null) return;
      onOpen?.call();
      final byteStream = body.stream.map<List<int>>((chunk) => chunk);
      await for (final event in parseSseByteStream(byteStream)) {
        if (cancelToken.isCancelled) return;
        yield event;
      }
    } on DioException catch (e) {
      final errBody = e.response?.data;
      if (errBody is ResponseBody) {
        unawaited(errBody.stream.drain<void>().catchError((_) {}));
      }
      if (cancelToken.isCancelled || e.type == DioExceptionType.cancel) {
        return;
      }
      throw _mapDioError(e);
    }
  }

  Future<dynamic> postJson(
    String path, {
    Object? data,
    int? loopbackPort,
    Duration? receiveTimeout,
    Map<String, dynamic>? queryParameters,
  }) {
    if (_isAuthSessionTransitionPath(path)) {
      advanceSessionEpoch();
    }
    return _withCsrfRetry(() async {
      final token = await ensureCsrfToken();
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: Options(
          receiveTimeout: receiveTimeout,
          extra: {'sessionEpoch': _sessionEpoch},
          headers: {
            // The API uses the loopback origin for both PayPal return URLs.
            if (loopbackPort != null) 'Origin': 'http://127.0.0.1:$loopbackPort',
            'X-CSRF-Token': token,
            if (data != null) 'Content-Type': 'application/json',
          },
        ),
      );
      return response.data;
    });
  }

  Future<dynamic> putJson(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) {
    return _withCsrfRetry(() async {
      final token = await ensureCsrfToken();
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: Options(
          extra: {'sessionEpoch': _sessionEpoch},
          headers: {
            'X-CSRF-Token': token,
            if (data != null) 'Content-Type': 'application/json',
          },
        ),
      );
      return response.data;
    });
  }

  Future<dynamic> deleteJson(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) {
    return _withCsrfRetry(() async {
      final token = await ensureCsrfToken();
      final response = await _dio.delete<dynamic>(
        path,
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: Options(
          extra: {'sessionEpoch': _sessionEpoch},
          headers: {
            'X-CSRF-Token': token,
            if (data != null) 'Content-Type': 'application/json',
          },
        ),
      );
      return response.data;
    });
  }

  /// Sends JSON when no file is attached, or `multipart/form-data` with `'payload'` + `'file'`.
  Future<dynamic> postPayloadWithOptionalFile(
    String path, {
    required Map<String, dynamic> payload,
    Uint8List? fileBytes,
    String? fileName,
    String? contentType,
  }) {
    if (fileBytes == null ||
        fileBytes.isEmpty ||
        fileName == null ||
        fileName.trim().isEmpty) {
      return postJson(path, data: payload);
    }

    return _withCsrfRetry(() async {
      final token = await ensureCsrfToken();
      final mimeType = _resolveMediaType(fileName, contentType);
      final formData = FormData.fromMap({
        'payload': jsonEncode(payload),
        'file': MultipartFile.fromBytes(
          fileBytes,
          filename: fileName.trim(),
          contentType: mimeType,
        ),
      });
      final response = await _dio.post<dynamic>(
        path,
        data: formData,
        options: Options(
          extra: {'sessionEpoch': _sessionEpoch},
          headers: {
            'X-CSRF-Token': token,
            'Content-Type': 'multipart/form-data',
          },
        ),
      );
      return response.data;
    });
  }

  Future<T> _withCsrfRetry<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (e) {
      if (_isCsrfRefreshError(e)) {
        clearCsrfToken();
        await ensureCsrfToken();
        try {
          return await action();
        } on DioException catch (retryError) {
          throw _mapDioError(retryError);
        }
      }
      throw _mapDioError(e);
    }
  }

  bool _isCsrfRefreshError(DioException e) {
    final status = e.response?.statusCode;
    if (status != 400) return false;
    final bodyText = _extractRawBodyText(e.response?.data);
    return bodyText.toLowerCase().contains('refresh the session');
  }

  String _extractRawBodyText(dynamic data) {
    if (data == null) return '';
    if (data is String) return data;
    if (data is List<int>) return utf8.decode(data, allowMalformed: true);
    if (data is Map) {
      return '${data['detail'] ?? ''} ${data['title'] ?? ''} ${data['message'] ?? ''}';
    }
    return data.toString();
  }

  NexusApiException _mapDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const NexusApiException(
        0,
        'Unable to reach the Nexus server. Check your connection and try again.',
      );
    }

    final response = e.response;
    final status = response?.statusCode ?? 0;
    final reqPath = e.requestOptions.path.toLowerCase();
    final isAuthEndpoint = reqPath == '/login' ||
        reqPath.endsWith('/login') ||
        reqPath == '/logout' ||
        reqPath.endsWith('/logout') ||
        reqPath == '/session' ||
        reqPath.endsWith('/session');
    if (status == 401 && !isAuthEndpoint) {
      final reqEpoch = e.requestOptions.extra['sessionEpoch'] as int?;
      if (reqEpoch == null || reqEpoch == _sessionEpoch) {
        advanceSessionEpoch();
        clearCsrfToken();
        unawaited(cookieJar.deleteAll());
        onUnauthorized?.call();
      }
    }
    final parsed = _parseProblemDetails(response?.data, status);
    return NexusApiException(status, parsed);
  }

  String _parseProblemDetails(dynamic data, int statusCode) {
    dynamic payload = data;
    if (payload is List<int>) {
      final decoded = utf8.decode(payload, allowMalformed: true);
      try {
        payload = jsonDecode(decoded);
      } catch (_) {
        payload = decoded;
      }
    } else if (payload is String) {
      final trimmed = payload.trim();
      if (trimmed.startsWith('{')) {
        try {
          payload = jsonDecode(trimmed);
        } catch (_) {
          // keep as raw string
        }
      }
    }

    if (payload is Map) {
      final detail = payload['detail']?.toString().trim();
      if (detail != null && detail.isNotEmpty) {
        return detail;
      }

      final errors = payload['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final messages = <String>[];
        for (final entry in errors.values) {
          if (entry is List) {
            for (final item in entry) {
              final text = item?.toString().trim();
              if (text != null && text.isNotEmpty) {
                messages.add(text);
              }
            }
          } else if (entry != null) {
            final text = entry.toString().trim();
            if (text.isNotEmpty) messages.add(text);
          }
        }
        if (messages.isNotEmpty) {
          return messages.join(' ');
        }
      }

      const genericTitles = <String>{
        'bad request',
        'unauthorized',
        'forbidden',
        'not found',
        'conflict',
        'too many requests',
        'internal server error',
      };
      final title = payload['title']?.toString().trim();
      if (title != null &&
          title.isNotEmpty &&
          !genericTitles.contains(title.toLowerCase())) {
        return title;
      }
    } else if (payload is String && payload.trim().isNotEmpty) {
      return payload.trim();
    }

    return switch (statusCode) {
      400 => 'Please verify the submitted fields and try again.',
      401 => 'Invalid credentials or expired session. Please sign in again.',
      403 => 'You do not have permission to perform this action.',
      404 => 'Requested record was not found.',
      409 => 'This record changed or conflicts with an existing entry.',
      429 => 'Too many attempts. Please wait a moment and try again.',
      >= 500 => 'The Nexus server encountered an error. Please try again.',
      _ => 'Request failed. Please try again.',
    };
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return const <String, dynamic>{};
  }

  Map<String, dynamic>? _cleanQuery(Map<String, dynamic>? query) {
    if (query == null || query.isEmpty) return null;
    final cleaned = <String, dynamic>{};
    for (final entry in query.entries) {
      final value = entry.value;
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      cleaned[entry.key] = value;
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  DioMediaType _resolveMediaType(String fileName, String? explicitContentType) {
    if (explicitContentType != null && explicitContentType.contains('/')) {
      try {
        return DioMediaType.parse(explicitContentType);
      } catch (_) {}
    }
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return DioMediaType('application', 'pdf');
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return DioMediaType('image', 'jpeg');
    }
    if (lower.endsWith('.webp')) {
      return DioMediaType('image', 'webp');
    }
    return DioMediaType('image', 'png');
  }
}
