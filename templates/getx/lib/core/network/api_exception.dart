import 'package:dio/dio.dart';

import '../error/app_error.dart';

/// 接口异常：业务错误码与 DioException 统一转换成 AppError
class ApiException implements Exception {
  const ApiException(this.code, this.message);

  final int code;
  final String message;

  AppError toAppError() => AppError(
        code == 401 ? AppErrorKind.unauthorized : AppErrorKind.badRequest,
        code: code,
        message: message,
      );

  static AppError fromDio(DioException error) {
    final status = error.response?.statusCode;
    final kind = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        AppErrorKind.timeout,
      DioExceptionType.connectionError => AppErrorKind.network,
      DioExceptionType.badResponse when status == 401 => AppErrorKind.unauthorized,
      DioExceptionType.badResponse when status != null && status < 500 =>
        AppErrorKind.badRequest,
      DioExceptionType.badResponse => AppErrorKind.server,
      _ => AppErrorKind.unknown,
    };
    return AppError(kind, code: status, message: error.message);
  }
}
