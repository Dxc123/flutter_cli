import 'package:app_template/models/models.dart';
import 'api_client.dart';
import 'api_paths.dart';

/// 登录模块接口
class AuthApi {
  AuthApi(this._client);

  final ApiClient _client;

  /// 提交请求体
  Future<LoginResult> login(LoginRequest req) => _client.post(
        ApiPaths.login,
        data: req.toJson(),
        parser: (json) => LoginResult.fromJson(json as Map<String, dynamic>),
      );
}
