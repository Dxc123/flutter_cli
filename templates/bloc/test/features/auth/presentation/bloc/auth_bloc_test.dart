import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_template/api/api_exception.dart';
import 'package:app_template/features/auth/presentation/bloc/auth_bloc.dart';

import '../../../../support/fake_auth_repository.dart';

void main() {
  group('AuthBloc', () {
    blocTest<AuthBloc, AuthState>(
      '没有本地会话时进入未登录状态',
      build: () => AuthBloc(FakeAuthRepository()),
      act: (bloc) => bloc.add(const AuthStarted()),
      expect: () => [const AuthState(status: AuthStatus.unauthenticated)],
    );

    blocTest<AuthBloc, AuthState>(
      '登录成功后进入已登录状态',
      build: () => AuthBloc(FakeAuthRepository()),
      seed: () => const AuthState(status: AuthStatus.unauthenticated),
      act: (bloc) => bloc.add(const AuthLoginRequested(phone: '13800000000', password: '123456')),
      expect: () => [
        const AuthState(status: AuthStatus.unauthenticated, submitting: true),
        const AuthState(status: AuthStatus.authenticated, user: FakeAuthRepository.user),
      ],
    );

    const error = ApiException(1001, '密码错误');
    blocTest<AuthBloc, AuthState>(
      '登录失败时保留未登录状态并带上错误',
      build: () => AuthBloc(FakeAuthRepository(loginError: error)),
      seed: () => const AuthState(status: AuthStatus.unauthenticated),
      act: (bloc) => bloc.add(const AuthLoginRequested(phone: '13800000000', password: 'x')),
      expect: () => [
        const AuthState(status: AuthStatus.unauthenticated, submitting: true),
        const AuthState(status: AuthStatus.unauthenticated, error: error),
      ],
    );
  });
}
