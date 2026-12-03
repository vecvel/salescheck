import 'dart:convert';

import 'package:dio/dio.dart';

import '../errors.dart';

/// A Dio set up for provider calls: JSON in and out, sensible timeouts.
Dio createAiDio() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    sendTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 90),
    responseType: ResponseType.json,
    contentType: Headers.jsonContentType,
  ),
);

/// Joins a base URL and a path without doubling or losing the slash.
String joinUrl(String base, String path) {
  final b = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  final p = path.startsWith('/') ? path : '/$path';
  return '$b$p';
}

Future<Map<String, Object?>> postJson(
  Dio dio,
  String url, {
  required Map<String, Object?> body,
  Map<String, String> headers = const {},
}) => _send(
  () => dio.post<Object?>(
    url,
    data: body,
    options: Options(headers: headers),
  ),
);

Future<Map<String, Object?>> getJson(
  Dio dio,
  String url, {
  Map<String, String> headers = const {},
}) => _send(() => dio.get<Object?>(url, options: Options(headers: headers)));

Future<Map<String, Object?>> _send(
  Future<Response<Object?>> Function() request,
) async {
  try {
    final res = await request();
    return _asMap(res.data);
  } on DioException catch (e) {
    throw _toAiException(e);
  }
}

Map<String, Object?> _asMap(Object? data) {
  if (data is Map) return data.cast<String, Object?>();
  if (data is String && data.isNotEmpty) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      // Falls through to the error below.
    }
  }
  throw const AiException(
    AiErrorKind.badResponse,
    'The provider sent an unexpected response.',
  );
}

AiException _toAiException(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return const AiException(
        AiErrorKind.network,
        'Could not reach the AI provider. Check the internet connection.',
      );
    default:
      break;
  }
  final status = e.response?.statusCode;
  final message =
      _errorMessage(e.response?.data) ??
      e.message ??
      'The AI provider returned an error.';
  final kind = switch (status) {
    401 || 403 => AiErrorKind.auth,
    402 || 429 => AiErrorKind.rateLimit,
    404 => AiErrorKind.model,
    null => AiErrorKind.network,
    _ => AiErrorKind.provider,
  };
  return AiException(
    kind,
    message,
    statusCode: status,
    code: _errorCode(e.response?.data),
    retryAfter: _retryAfter(e.response?.headers.value('retry-after')),
  );
}

/// The `code` in `{"error":{"code":".."}}`, when it is a string.
String? _errorCode(Object? data) {
  Object? body = data;
  if (data is String) {
    try {
      body = jsonDecode(data);
    } on FormatException {
      return null;
    }
  }
  if (body is List && body.isNotEmpty) body = body.first;
  if (body is Map) {
    final error = body['error'];
    if (error is Map && error['code'] is String) return error['code'] as String;
  }
  return null;
}

/// `Retry-After` in seconds; the HTTP-date form is ignored.
Duration? _retryAfter(String? header) {
  final seconds = int.tryParse(header?.trim() ?? '');
  if (seconds == null || seconds < 0) return null;
  return Duration(seconds: seconds);
}

/// Pulls a readable message out of the error bodies providers send:
/// `{"error":{"message":..}}`, `{"error":"..."}` or `[{"error":{..}}]`.
String? _errorMessage(Object? data) {
  Object? body = data;
  if (data is String) {
    try {
      body = jsonDecode(data);
    } on FormatException {
      return data.isEmpty ? null : data;
    }
  }
  if (body is List && body.isNotEmpty) body = body.first;
  if (body is Map) {
    final error = body['error'];
    if (error is Map && error['message'] is String) {
      return error['message'] as String;
    }
    if (error is String) return error;
    if (body['message'] is String) return body['message'] as String;
  }
  return null;
}

/// Decodes a JSON object string from a tool call; keeps the raw text when
/// the model sent something that isn't valid JSON, so the tool can say so.
Map<String, Object?> decodeArguments(Object? raw) {
  if (raw is Map) return raw.cast<String, Object?>();
  if (raw is String) {
    if (raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      // Falls through.
    }
    return {'_invalidArguments': raw};
  }
  return const {};
}
