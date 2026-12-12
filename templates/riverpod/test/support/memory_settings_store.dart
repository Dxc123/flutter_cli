import 'package:app_template/core/storage/settings_store.dart';

/// 内存版 SettingsStore：单测不依赖 SharedPreferences 插件
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([Map<String, Object>? initial]) : _values = {...?initial};

  final Map<String, Object> _values;

  @override
  T? read<T>(String key) => _values[key] as T?;

  @override
  Future<void> write(String key, Object value) async => _values[key] = value;

  @override
  Future<void> remove(String key) async => _values.remove(key);
}
