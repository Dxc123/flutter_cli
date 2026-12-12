part of 'auth_bloc.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

final class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.submitting = false,
    this.error,
  });

  final AuthStatus status;
  final User? user;

  /// 登录请求进行中
  final bool submitting;

  /// 最近一次登录失败的原因
  final ApiException? error;

  AuthState copyWith({
    AuthStatus? status,
    User? user,
    bool? submitting,
    ApiException? Function()? error,
  }) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        submitting: submitting ?? this.submitting,
        error: error == null ? this.error : error(),
      );

  @override
  List<Object?> get props => [status, user?.id, submitting, error];
}
