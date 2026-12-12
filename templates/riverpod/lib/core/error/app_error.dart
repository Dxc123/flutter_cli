import 'package:app_template/l10n/app_localizations.dart';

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
  String message(AppLocalizations l10n) => switch (this) {
        AppErrorKind.network => l10n.errorNetwork,
        AppErrorKind.timeout => l10n.errorTimeout,
        AppErrorKind.unauthorized => l10n.errorUnauthorized,
        AppErrorKind.badRequest => l10n.errorBadRequest,
        AppErrorKind.server => l10n.errorServer,
        AppErrorKind.unknown => l10n.errorUnknown,
      };
}

/// 任意异常转换成错误类型
AppErrorKind errorKindOf(Object error) =>
    error is AppError ? error.kind : AppErrorKind.unknown;
