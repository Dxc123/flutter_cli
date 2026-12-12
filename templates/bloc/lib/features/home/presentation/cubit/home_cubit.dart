import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:app_template/api/api_exception.dart';
import 'package:app_template/models/models.dart';
import '../../repository/home_repository.dart';

part 'home_state.dart';

/// 简单页面用 Cubit
class HomeCubit extends Cubit<HomeState> {
  HomeCubit(this._repository) : super(const HomeState());

  final HomeRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: HomeStatus.loading, error: () => null));
    try {
      final page = await _repository.fetchUsers(page: 1);
      if (isClosed) return;
      emit(state.copyWith(status: HomeStatus.success, users: page.list));
    } on ApiException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(status: HomeStatus.failure, error: () => error));
    }
  }
}
