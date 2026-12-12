import 'package:app_template/api/api_exception.dart';
import 'package:app_template/api/auth_api.dart';
import 'package:app_template/core/storage/local_storage.dart';
import 'package:app_template/models/models.dart';

/// 调用 api，处理会话持久化；Bloc 不直接调用 api
class AuthRepository {
  AuthRepository(this._api, this._storage);

  final AuthApi _api;
  final LocalStorage _storage;

  /// 启动时恢复会话，未登录返回 null
  Future<User?> restore() async {
    await _storage.loadSession();
    return _storage.user;
  }

  Future<User> login({required String phone, required String password}) async {
    final result = await _api.login(LoginRequest(phone: phone, password: password));
    if (result.token.isEmpty) {
      throw const ApiException(-1, 'Empty token', type: ApiErrorType.server);
    }
    await _storage.saveSession(token: result.token, user: result.user);
    return result.user;
  }

  Future<void> logout() => _storage.clearSession();
}
