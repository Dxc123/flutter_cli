import 'package:app_template/core/api/index.dart';
import 'package:app_template/core/error/app_error.dart';
import 'package:app_template/core/models/index.dart';
import 'package:app_template/core/network/api_client.dart';

/// 调用 ApiClient，负责请求与解析
class AuthRemoteDataSource {
  AuthRemoteDataSource(this._client);

  final ApiClient _client;

  Future<ApiLoginEntity> login({required String account, required String password}) async {
    final response = await _client.request<ApiLoginEntity>(
      AuthApi.login, // 路径来自 core/api
      data: ApiRequestAccountPasswordModel(account: account, password: password).toJson(),
      parser: (raw) => ApiLoginEntity.fromJson(asJsonMap(raw)),
    );
    final data = response.data;
    if (data == null) throw const AppError(AppErrorKind.server);
    return data;
  }
}
