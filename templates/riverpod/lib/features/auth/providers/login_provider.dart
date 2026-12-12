import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/error/app_error.dart';
import 'auth_session_provider.dart';
import 'models/login_state.dart';

final loginProvider =
    NotifierProvider.autoDispose<LoginNotifier, LoginState>(LoginNotifier.new);

class LoginNotifier extends AutoDisposeNotifier<LoginState> {
  @override
  LoginState build() => const LoginState();

  /// 登录成功后路由守卫会根据会话自动跳转；失败时返回错误类型
  Future<AppErrorKind?> submit({required String account, required String password}) async {
    if (state.submitting) return null;
    state = state.copyWith(submitting: true, error: () => null);
    try {
      await ref
          .read(authSessionProvider.notifier)
          .signIn(account: account, password: password);
      state = state.copyWith(submitting: false);
      return null;
    } catch (error) {
      final kind = errorKindOf(error);
      state = state.copyWith(submitting: false, error: () => kind);
      return kind;
    }
  }
}
