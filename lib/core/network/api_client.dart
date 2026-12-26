import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/token_storage.dart';

const _redactedKeys = {
  'authorization',
  'accesstoken',
  'idtoken',
  'identitytoken',
  'token',
  'fcmtoken',
  'password',
  'code',
  'handoverotp',
  'returnotp',
  'razorpaysignature',
  'signature',
  'payoutaccountnumber',
};

dynamic _redactSensitive(dynamic value) {
  if (value is Map) {
    return value.map((k, v) {
      final key = k.toString();
      if (_redactedKeys.contains(key.toLowerCase())) {
        return MapEntry(key, '***');
      }
      return MapEntry(key, _redactSensitive(v));
    });
  }
  if (value is List) {
    return value.map(_redactSensitive).toList();
  }
  return value;
}

String _formatLogBody(dynamic data, {int maxChars = 1200}) {
  if (data == null) return 'null';
  String text;
  try {
    text = jsonEncode(_redactSensitive(data));
  } catch (_) {
    text = data.toString();
  }
  if (text.length > maxChars) {
    return '${text.substring(0, maxChars)}… (${text.length} chars)';
  }
  return text;
}

String _elapsedMs(RequestOptions options) {
  final start = options.extra['_reqStartMs'];
  if (start is int) {
    return '${DateTime.now().millisecondsSinceEpoch - start}ms';
  }
  return '?ms';
}

String _endpointLabel(RequestOptions options) {
  final query = options.queryParameters.isEmpty ? '' : '?${Uri(queryParameters: options.queryParameters.map((k, v) => MapEntry(k, v?.toString() ?? ''))).query}';
  return '${options.method} ${options.path}$query';
}

class ApiConfig {
  // Override at build time with: --dart-define=API_BASE_URL=http://localhost:4000/api/v1
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://usrexo-backend.onrender.com/api/v1',
  );
}

String extractApiError(Object error, [String fallback = 'Something went wrong. Please try again.']) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final msg = data['message'];
      return msg is List ? msg.join(', ') : msg.toString();
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'Server is waking up or unreachable. Please tap once more in a few seconds.';
    }
  }
  final raw = error.toString();
  if (raw.startsWith('Exception: ')) {
    return raw.replaceFirst('Exception: ', '');
  }
  return fallback;
}

final dioProvider = Provider<Dio>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  final dio = Dio(BaseOptions(
    baseUrl: ApiConfig.baseUrl,
    connectTimeout: const Duration(seconds: 60),
    receiveTimeout: const Duration(seconds: 60),
    headers: const {'Content-Type': 'application/json'},
  ));

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await storage.readToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        if (kDebugMode) {
          options.extra['_reqStartMs'] = DateTime.now().millisecondsSinceEpoch;
          debugPrint('[API] → ${_endpointLabel(options)}');
        }
        return handler.next(options);
      },
      onResponse: (response, handler) {
        if (kDebugMode) {
          final opts = response.requestOptions;
          debugPrint(
            '[API] ← ${response.statusCode} ${_endpointLabel(opts)} (${_elapsedMs(opts)})\n'
            '      ${_formatLogBody(response.data)}',
          );
        }
        return handler.next(response);
      },
      onError: (err, handler) async {
        if (kDebugMode) {
          final opts = err.requestOptions;
          final code = err.response?.statusCode?.toString() ?? err.type.name;
          final body = err.response?.data ?? err.message;
          debugPrint(
            '[API] ✗ $code ${_endpointLabel(opts)} (${_elapsedMs(opts)})\n'
            '      ${_formatLogBody(body)}',
          );
        }
        if (err.response?.statusCode == 401) {
          await storage.clearToken();
        }
        return handler.next(err);
      },
    ),
  );

  return dio;
});
