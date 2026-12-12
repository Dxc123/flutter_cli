import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../constants/app_constants.dart';
import '../logging/app_logger.dart';
import 'request_context.dart';

final dioProvider = Provider<Dio>((ref) {
  final dio = createDio(ref.watch(appEnvironmentProvider), ref.watch(requestContextProvider));
  ref.onDispose(dio.close);
  return dio;
});

/// 创建 Dio：baseUrl、超时、公共头、日志
Dio createDio(AppEnvironment environment, RequestContext context) {
  final dio = Dio(
    BaseOptions(
      baseUrl: environment.apiBaseUrl,
      connectTimeout: AppConstants.connectTimeout,
      receiveTimeout: AppConstants.receiveTimeout,
      contentType: Headers.jsonContentType,
    ),
  );
  dio.interceptors.add(_HeaderInterceptor(context));
  if (kDebugMode) {
    dio.interceptors.add(
      LogInterceptor(
        requestBody: true,
        responseBody: true,
        logPrint: (object) => appLogger.fine(object.toString()),
      ),
    );
  }
  return dio;
}

class _HeaderInterceptor extends Interceptor {
  _HeaderInterceptor(this._context);

  final RequestContext _context;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Accept-Language'] = _context.languageTag;
    final token = _context.token;
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}
