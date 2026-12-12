/// 可生成的 Flutter 项目类型，对应三份目录结构规范。
enum ProjectType {
  getx('GetX', 'GetxController + Bindings + GetPage，GetStorage，isar_community'),
  bloc('Bloc', 'flutter_bloc + get_it + go_router，hive_ce，gen-l10n'),
  riverpod('Riverpod', 'flutter_riverpod 2.x + go_router，shared_preferences，isar_plus');

  const ProjectType(this.label, this.description);

  final String label;
  final String description;

  /// 是否使用 gen-l10n（ARB）。GetX 使用 Translations，不需要。
  bool get usesGenL10n => this != ProjectType.getx;

  /// 本地数据库（Isar）是否可选。Bloc 规范使用 hive_ce，不生成 Isar。
  bool get supportsDatabase => this != ProjectType.bloc;

  /// 按名称解析（忽略大小写），无法识别时返回 null。
  static ProjectType? tryParse(String value) =>
      values.asNameMap()[value.trim().toLowerCase()];
}

const _flutterSdk = {'sdk': 'flutter'};

/// 写入 pubspec.yaml `dependencies` 的依赖：包名 → 版本约束或 sdk 声明。
Map<String, Object> projectDependencies(ProjectType type, {required bool db}) {
  final useDb = db && type.supportsDatabase;
  return switch (type) {
    ProjectType.getx => {
        'flutter_localizations': _flutterSdk,
        'get': '^4.7.3',
        'get_storage': '^2.1.1',
        'flutter_secure_storage': '^10.0.0',
        'dio': '^5.9.0',
        'json_annotation': '^4.12.0',
        'flutter_smart_dialog': '^4.9.8',
        'logging': '^1.3.0',
        if (useDb) ...{
          'isar_community': '3.4.1',
          'isar_community_flutter_libs': '3.4.1',
          'path_provider': '^2.1.5',
        },
      },
    ProjectType.bloc => {
        'flutter_localizations': _flutterSdk,
        'intl': 'any',
        'flutter_bloc': '^9.1.1',
        'equatable': '^2.0.7',
        'get_it': '^9.0.0',
        'go_router': '^17.0.0',
        'dio': '^5.9.0',
        'json_annotation': '^4.12.0',
        'hive_ce': '^2.11.0',
        'hive_ce_flutter': '^2.3.0',
        'flutter_secure_storage': '^10.0.0',
      },
    ProjectType.riverpod => {
        'flutter_localizations': _flutterSdk,
        'intl': 'any',
        'flutter_riverpod': '^2.6.1',
        'go_router': '^17.0.0',
        'dio': '^5.9.0',
        'json_annotation': '^4.12.0',
        'shared_preferences': '^2.5.0',
        'flutter_secure_storage': '^10.0.0',
        'flutter_smart_dialog': '^4.9.8',
        'logging': '^1.3.0',
        if (useDb) ...{
          'isar_plus': '^1.2.6',
          'isar_plus_flutter_libs': '^1.2.6',
          'path_provider': '^2.1.5',
        },
      },
  };
}

/// 写入 pubspec.yaml `dev_dependencies` 的依赖。
Map<String, Object> projectDevDependencies(ProjectType type, {required bool db}) {
  final useDb = db && type.supportsDatabase;
  return {
    'build_runner': '^2.4.0',
    'json_serializable': '^6.9.0',
    if (type == ProjectType.getx && useDb) 'isar_community_generator': '3.4.1',
    if (type == ProjectType.bloc) 'bloc_test': '^10.0.0',
  };
}
