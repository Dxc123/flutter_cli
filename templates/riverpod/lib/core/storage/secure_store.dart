import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'storage_keys.dart';

final secureStoreProvider = Provider<SecureStore>(
  (ref) => SecureStore(const FlutterSecureStorage()),
);

/// 会话凭证存储（token 等敏感数据不放 SharedPreferences）
class SecureStore {
  SecureStore(this._storage);

  final FlutterSecureStorage _storage;

  Future<String?> readSession() => _storage.read(key: StorageKeys.session);

  Future<void> writeSession(String value) =>
      _storage.write(key: StorageKeys.session, value: value);

  Future<void> deleteSession() => _storage.delete(key: StorageKeys.session);
}
