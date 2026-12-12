import 'package:app_template/core/error/app_error.dart';

/// 登录表单状态
class LoginState {
  const LoginState({this.submitting = false, this.error});

  final bool submitting;

  /// 最近一次提交的错误，页面显示后不清除也不影响下次提交
  final AppErrorKind? error;

  LoginState copyWith({bool? submitting, AppErrorKind? Function()? error}) => LoginState(
        submitting: submitting ?? this.submitting,
        error: error == null ? this.error : error(),
      );
}
