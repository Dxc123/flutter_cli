part of 'home_cubit.dart';

enum HomeStatus { initial, loading, success, failure }

final class HomeState extends Equatable {
  const HomeState({
    this.status = HomeStatus.initial,
    this.users = const [],
    this.error,
  });

  final HomeStatus status;
  final List<User> users;
  final ApiException? error;

  HomeState copyWith({HomeStatus? status, List<User>? users, ApiException? Function()? error}) =>
      HomeState(
        status: status ?? this.status,
        users: users ?? this.users,
        error: error == null ? this.error : error(),
      );

  @override
  List<Object?> get props => [status, users, error];
}
