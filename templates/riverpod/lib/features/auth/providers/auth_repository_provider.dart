import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/network/api_client.dart';
import 'package:app_template/core/storage/secure_store.dart';
import 'datasources/auth_local_data_source.dart';
import 'datasources/auth_remote_data_source.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>(
  (ref) => AuthRemoteDataSource(ref.watch(apiClientProvider)),
);

final authLocalDataSourceProvider = Provider<AuthLocalDataSource>(
  (ref) => AuthLocalDataSource(ref.watch(secureStoreProvider)),
);
