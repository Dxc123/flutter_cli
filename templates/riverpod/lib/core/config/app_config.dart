import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 运行环境配置，字段由 `--dart-define-from-file=.env.<flavor>.json` 注入。
class AppEnvironment {
  const AppEnvironment({required this.flavor, required this.apiBaseUrl});

  factory AppEnvironment.fromDefines() => const AppEnvironment(
        flavor: String.fromEnvironment('FLAVOR', defaultValue: 'dev'),
        apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
      );

  final String flavor;
  final String apiBaseUrl;

  /// 必填配置是否齐全；未配置时停留在启动页并给出提示。
  bool get isConfigured => apiBaseUrl.isNotEmpty;
}

/// 测试时 override 成测试配置
final appEnvironmentProvider = Provider<AppEnvironment>((ref) => AppEnvironment.fromDefines());
