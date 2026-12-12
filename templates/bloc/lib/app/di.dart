import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_ce/hive.dart';

import 'package:app_template/api/api_client.dart';
import 'package:app_template/api/auth_api.dart';
import 'package:app_template/api/interceptors/auth_interceptor.dart';
import 'package:app_template/api/interceptors/log_interceptor.dart';
import 'package:app_template/api/user_api.dart';
import 'package:app_template/core/storage/local_storage.dart';
import 'package:app_template/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:app_template/features/auth/repository/auth_repository.dart';
import 'package:app_template/features/home/repository/home_repository.dart';

final getIt = GetIt.instance;

/// 依赖注入注册：main.dart 中 runApp 前调用
void configureDependencies() {
  getIt
    ..registerSingleton<LocalStorage>(
      LocalStorage(Hive.box<Object>(LocalStorage.boxName), const FlutterSecureStorage()),
    )
    ..registerLazySingleton<Dio>(
      () => ApiClient.createDio(
        interceptors: [
          AuthInterceptor(
            tokenProvider: () => getIt<LocalStorage>().token,
            onUnauthorized: () => getIt<AuthBloc>().add(const AuthLogoutRequested()),
          ),
          if (kDebugMode) AppLogInterceptor(),
        ],
      ),
    )
    ..registerLazySingleton<ApiClient>(() => ApiClient(getIt()))
    ..registerLazySingleton<AuthApi>(() => AuthApi(getIt()))
    ..registerLazySingleton<UserApi>(() => UserApi(getIt()))
    ..registerLazySingleton<AuthRepository>(() => AuthRepository(getIt(), getIt()))
    ..registerLazySingleton<HomeRepository>(() => HomeRepository(getIt()))
    // 全局 Bloc：在 app.dart 中通过 BlocProvider.value 提供
    ..registerLazySingleton<AuthBloc>(() => AuthBloc(getIt())..add(const AuthStarted()));
}
