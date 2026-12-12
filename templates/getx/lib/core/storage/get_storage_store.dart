import 'package:get_storage/get_storage.dart';

import 'settings_store.dart';

/// GetStorage 实现：明文 JSON 文件，敏感数据用 SecureStore
class GetStorageStore implements SettingsStore {
  GetStorageStore(this._box);

  final GetStorage _box;

  /// 发布后不能改名
  static const container = 'app';

  static Future<GetStorageStore> create() async {
    await GetStorage.init(container);
    return GetStorageStore(GetStorage(container));
  }

  @override
  T? read<T>(String key) => _box.read<T>(key);

  @override
  Future<void> write(String key, Object value) => _box.write(key, value);

  @override
  Future<void> remove(String key) => _box.remove(key);
}
