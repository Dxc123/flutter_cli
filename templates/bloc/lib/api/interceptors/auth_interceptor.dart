import 'package:dio/dio.dart';

/// 注入 token、401 处理
class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.tokenProvider, required this.onUnauthorized});

  final String? Function() tokenProvider;
  final void Function() onUnauthorized;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = tokenProvider();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) onUnauthorized();
    handler.next(err);
  }
}
