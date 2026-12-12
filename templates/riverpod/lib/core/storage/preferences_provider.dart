import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_store.dart';

/// KV 存储：默认抛异常，在 bootstrap 中 override；测试时替换为内存实现
final preferencesProvider = Provider<SettingsStore>(
  (ref) => throw StateError('preferencesProvider must be overridden in bootstrap'),
);

/// SharedPreferences 实现
class PreferencesStore implements SettingsStore {
  PreferencesStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  T? read<T>(String key) {
    final value = _preferences.get(key);
    return value is T ? value : null;
  }

  @override
  Future<void> write(String key, Object value) async {
    switch (value) {
      case String v:
        await _preferences.setString(key, v);
      case bool v:
        await _preferences.setBool(key, v);
      case int v:
        await _preferences.setInt(key, v);
      case double v:
        await _preferences.setDouble(key, v);
      case List<String> v:
        await _preferences.setStringList(key, v);
      default:
        throw ArgumentError.value(value, 'value', 'Unsupported type ${value.runtimeType}');
    }
  }

  @override
  Future<void> remove(String key) => _preferences.remove(key);
}
