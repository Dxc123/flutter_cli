/// 全局常量（环境地址、超时时间等）
abstract final class AppConstants {
  /// 接口地址，通过 `--dart-define-from-file=.env.dev.json` 注入
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.example.com',
  );

  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 20);
}
