import 'package:dio/dio.dart';

import 'package:app_template/l10n/app_localizations.dart';

enum ApiErrorType { network, timeout, unauthorized, server, business, unknown }

/// 接口异常定义（code、message）
class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.type = ApiErrorType.business});

  factory ApiException.fromDio(DioException error) {
    final status = error.response?.statusCode ?? -1;
    final type = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        ApiErrorType.timeout,
      DioExceptionType.connectionError => ApiErrorType.network,
      DioExceptionType.badResponse when status == 401 => ApiErrorType.unauthorized,
      DioExceptionType.badResponse => ApiErrorType.server,
      _ => ApiErrorType.unknown,
    };
    return ApiException(status, error.message ?? '', type: type);
  }

  final int code;
  final String message;
  final ApiErrorType type;

  @override
  String toString() => 'ApiException(${type.name}, code: $code, message: $message)';
}

extension ApiExceptionText on ApiException {
  /// 展示给用户的文案：业务错误优先显示后端 msg
  String localizedMessage(AppLocalizations l10n) => switch (type) {
        ApiErrorType.network => l10n.errorNetwork,
        ApiErrorType.timeout => l10n.errorTimeout,
        ApiErrorType.unauthorized => l10n.errorUnauthorized,
        ApiErrorType.server => l10n.errorServer,
        ApiErrorType.business when message.isNotEmpty => message,
        _ => l10n.errorUnknown,
      };
}
