/// 存储 key 常量，发布后不能修改取值
abstract final class StorageKeys {
  static const locale = 'settings_locale';
  static const themeMode = 'settings_theme_mode';
  static const lastLoginAccount = 'auth_last_login_account';

  /// SecureStore 中的会话
  static const session = 'auth_session';
}
