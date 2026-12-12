/// 文案 key：常量名 lowerCamelCase，值 snake_case，按页面 / 模块加前缀。
/// 业务只写 LocaleKeys.xxx.tr，不写字符串字面量 key。
abstract final class LocaleKeys {
  static const commonConfirm = 'common_confirm';
  static const commonCancel = 'common_cancel';
  static const commonRetry = 'common_retry';
  static const commonLoading = 'common_loading';
  static const commonEmpty = 'common_empty';

  static const errorNetwork = 'error_network';
  static const errorTimeout = 'error_timeout';
  static const errorUnauthorized = 'error_unauthorized';
  static const errorBadRequest = 'error_bad_request';
  static const errorServer = 'error_server';
  static const errorUnknown = 'error_unknown';

  static const bootstrapFailed = 'bootstrap_failed';
  static const notFoundTitle = 'not_found_title';
  static const notFoundBackHome = 'not_found_back_home';
  static const splashNotConfigured = 'splash_not_configured';

  static const loginTitle = 'login_title';
  static const loginAccount = 'login_account';
  static const loginPassword = 'login_password';
  static const loginSubmit = 'login_submit';
  static const loginInputRequired = 'login_input_required';

  static const homeTabMessage = 'home_tab_message';
  static const homeTabMe = 'home_tab_me';

  static const messageTitle = 'message_title';

  static const meTitle = 'me_title';
  static const meSettings = 'me_settings';
  static const meLogout = 'me_logout';
  static const meLogoutConfirm = 'me_logout_confirm';

  static const settingsTitle = 'settings_title';
  static const settingsLanguage = 'settings_language';
  static const settingsTheme = 'settings_theme';
  static const settingsThemeSystem = 'settings_theme_system';
  static const settingsThemeLight = 'settings_theme_light';
  static const settingsThemeDark = 'settings_theme_dark';
}
