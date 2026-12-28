import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../cli_create_project/project_type.dart';
import '../utils/cli_project_files.dart';

/// 命令无法继续执行（参数、项目结构或输入数据有问题），[message] 直接展示给用户。
class CliException implements Exception {
  const CliException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 按《Flutter项目(Bloc / Riverpod)通用目录结构模版规范》组织的 Flutter 项目。
class FlutterProject {
  FlutterProject._(this.root, this.packageName, this._dependencies);

  final Directory root;

  /// pubspec.yaml 中的 `name`，用于 `package:` 导入。
  final String packageName;

  final Set<String> _dependencies;

  /// 按依赖判断的项目类型；没有使用已知的状态管理时为 null。
  ///
  /// 同时用了 GetX 时按 GetX 处理，同时用了 Bloc 和 Riverpod 时按 Bloc 处理，可用命令行 `-t` 指定。
  ProjectType? get type {
    if (hasDependency('get')) return ProjectType.getx;
    if (hasDependency('flutter_bloc')) return ProjectType.bloc;
    if (hasDependency('flutter_riverpod') || hasDependency('hooks_riverpod')) {
      return ProjectType.riverpod;
    }
    return null;
  }

  /// 从 [start] 向上查找 pubspec.yaml 所在的项目，找不到或没有 `name` 时返回 null。
  static FlutterProject? find(Directory start) {
    final root = findProjectRoot(start);
    final pubspec = File(p.join(root.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? yaml;
    try {
      yaml = loadYaml(_readText(pubspec, 'pubspec.yaml'));
    } on YamlException catch (e) {
      throw CliException('pubspec.yaml 解析失败: ${e.message}');
    }
    if (yaml is! Map || yaml['name'] is! String) return null;
    return FlutterProject._(root, yaml['name'] as String, {
      for (final section in ['dependencies', 'dev_dependencies'])
        if (yaml[section] case final Map deps) ...deps.keys.whereType<String>(),
    });
  }

  /// 同 [find]，找不到或类型不在 [types] 中时抛出说明原因的 [CliException]。
  static FlutterProject require(Directory start, Set<ProjectType> types) {
    final project = find(start);
    if (project != null && types.contains(project.type)) return project;
    final names = [for (final type in types) type.label].join(' 或 ');
    final packages = [for (final type in types) 'flutter_${type.name}'].join(' 或 ');
    final option = [for (final type in types) type.name].join(' | ');
    throw CliException('当前目录不在 $names 项目中（pubspec.yaml 需依赖 $packages 且未使用 get）。'
        '新项目用 cli create project:<名称> -t $option，已有项目用 cli init -t $option');
  }

  bool hasDependency(String name) => _dependencies.contains(name);

  /// 相对项目根目录的路径（一律用 `/` 分隔）对应的文件。
  File file(String relative) => File(p.joinAll([root.path, ...p.posix.split(relative)]));

  bool exists(String relative) => file(relative).existsSync();

  /// 文件内容（换行统一为 LF），不存在时返回 null。
  String? read(String relative) {
    final f = file(relative);
    return f.existsSync() ? _readText(f, relative).replaceAll('\r\n', '\n') : null;
  }

  /// `lib/` 下文件的 package 导入路径：`lib/api/x.dart` → `package:<name>/api/x.dart`。
  String packageUri(String libPath) =>
      'package:$packageName/${p.posix.relative(libPath, from: 'lib')}';
}

String _readText(File file, String label) {
  try {
    return file.readAsStringSync();
  } on FileSystemException catch (e) {
    throw CliException('$label 读取失败（需为 UTF-8 编码）: ${e.osError?.message ?? e.message}');
  }
}

final _snakeName = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');

/// 校验小写蛇形命名（页面、模块、模型文件名），不合法时抛出 [FormatException]。
void checkSnakeName(String label, String name) {
  if (!_snakeName.hasMatch(name)) {
    throw FormatException('$label不合法: "$name"，请使用小写蛇形命名，如 user_detail');
  }
}

/// user_detail → UserDetail
String pascalCase(String snake) => snake
    .split('_')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join();

/// user_detail → userDetail
String camelCase(String snake) {
  final pascal = pascalCase(snake);
  return pascal.isEmpty ? pascal : pascal[0].toLowerCase() + pascal.substring(1);
}

/// 任意写法（userName、user-name、UserName、HTTPCode）→ user_name / http_code。
/// 不含字母数字时返回空串。
String snakeCase(String value) => value
    .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
    .replaceAllMapped(RegExp(r'([A-Z]+)([A-Z][a-z])'), (m) => '${m[1]}_${m[2]}')
    .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '')
    .toLowerCase();

/// 任何位置都不能用作名称的关键字。
const dartKeywords = {
  'assert', 'break', 'case', 'catch', 'class', 'const', 'continue', 'default', 'do', 'dynamic', //
  'else', 'enum', 'extends', 'false', 'final', 'finally', 'for', 'if', 'in', 'is', 'new', 'null',
  'rethrow', 'return', 'super', 'switch', 'this', 'throw', 'true', 'try', 'var', 'void', 'while',
  'with',
};

/// 关键字和内置标识符（import、get 等）：后者可以用作成员名，但用作参数名容易出错。
const dartReservedWords = {
  'abstract', 'as', 'assert', 'async', 'await', 'break', 'case', 'catch', 'class', //
  'const', 'continue', 'covariant', 'default', 'deferred', 'do', 'dynamic', 'else',
  'enum', 'export', 'extends', 'extension', 'external', 'factory', 'false', 'final',
  'finally', 'for', 'function', 'get', 'if', 'implements', 'import', 'in', 'interface',
  'is', 'late', 'library', 'mixin', 'new', 'null', 'operator', 'part', 'required',
  'rethrow', 'return', 'set', 'static', 'super', 'switch', 'this', 'throw', 'true',
  'try', 'typedef', 'var', 'void', 'while', 'with', 'yield',
};
