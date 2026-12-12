/// 运行环境配置，字段由 `--dart-define-from-file=.env.<flavor>.json` 注入。
class AppEnvironment {
  const AppEnvironment({required this.flavor, required this.apiBaseUrl});

  factory AppEnvironment.fromDefines() => const AppEnvironment(
        flavor: String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
        apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
      );

  final String flavor;
  final String apiBaseUrl;

  /// 必填配置是否齐全；未配置时启动页给出提示，不进入业务页面。
  bool get isConfigured => apiBaseUrl.isNotEmpty;
}
