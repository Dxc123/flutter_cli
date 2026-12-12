import 'dart:convert';

import 'package:app_template/core/models/api_auth_entity.dart';
import 'package:app_template/core/storage/secure_store.dart';

/// 会话持久化：保存登录接口返回的实体，恢复时重新转换成业务模型
class AuthLocalDataSource {
  AuthLocalDataSource(this._store);

  final SecureStore _store;

  Future<ApiLoginEntity?> read() async {
    final raw = await _store.readSession();
    if (raw == null) return null;
    return ApiLoginEntity.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> save(ApiLoginEntity entity) => _store.writeSession(jsonEncode(entity.toJson()));

  Future<void> clear() => _store.deleteSession();
}
