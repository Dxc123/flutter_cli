/// KV 存储抽象：业务只依赖这个接口，测试时注册内存实现
abstract interface class SettingsStore {
  T? read<T>(String key);

  Future<void> write(String key, Object value);

  Future<void> remove(String key);
}
