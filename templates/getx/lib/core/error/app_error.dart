import '../../l10n/locale_keys.dart';

/// 统一错误类型，UI 根据 kind 映射成文案
enum AppErrorKind { network, timeout, unauthorized, badRequest, server, unknown }

class AppError implements Exception {
  const AppError(this.kind, {this.code, this.message});

  final AppErrorKind kind;

  /// 业务错误码或 HTTP 状态码
  final int? code;

  /// 后端返回的原始信息，仅用于日志排查，不直接展示
  final String? message;

  @override
  String toString() => 'AppError(${kind.name}, code: $code, message: $message)';
}

extension AppErrorKindText on AppErrorKind {
  /// 对应的文案 key，显示时再 .tr
  String get localeKey => switch (this) {
        AppErrorKind.network => LocaleKeys.errorNetwork,
        AppErrorKind.timeout => LocaleKeys.errorTimeout,
        AppErrorKind.unauthorized => LocaleKeys.errorUnauthorized,
        AppErrorKind.badRequest => LocaleKeys.errorBadRequest,
        AppErrorKind.server => LocaleKeys.errorServer,
        AppErrorKind.unknown => LocaleKeys.errorUnknown,
      };
}

/// 按名称解析错误类型（StateMixin 的 error 只能传字符串）
AppErrorKind parseAppErrorKind(String? name) =>
    AppErrorKind.values.asNameMap()[name] ?? AppErrorKind.unknown;
