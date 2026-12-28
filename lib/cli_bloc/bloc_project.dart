import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../utils/cli_project_files.dart';

/// 命令无法继续执行（参数、项目结构或输入数据有问题），[message] 直接展示给用户。
class BlocCliException implements Exception {
  const BlocCliException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 按《Flutter项目(Bloc)通用目录结构模版规范》组织的 Flutter 项目。
class BlocProject {
  BlocProject._(this.root, this.packageName, this._dependencies);

  final Directory root;

  /// pubspec.yaml 中的 `name`，用于 `package:` 导入。
  final String packageName;

  final Set<String> _dependencies;

  /// 从 [start] 向上查找；不在 Flutter 项目内，或项目没有用 flutter_bloc（或同时用了 GetX）时返回 null。
  ///
  /// [force] 为 true 时不检查依赖，只要求存在 pubspec.yaml（对应命令行 `-t bloc`）。
  static BlocProject? find(Directory start, {bool force = false}) {
    final root = findProjectRoot(start);
    final pubspec = File(p.join(root.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? yaml;
    try {
      yaml = loadYaml(_readText(pubspec, 'pubspec.yaml'));
    } on YamlException catch (e) {
      throw BlocCliException('pubspec.yaml 解析失败: ${e.message}');
    }
    if (yaml is! Map || yaml['name'] is! String) return null;
    final dependencies = {
      for (final section in ['dependencies', 'dev_dependencies'])
        if (yaml[section] case final Map deps) ...deps.keys.whereType<String>(),
    };
    final isBloc = dependencies.contains('flutter_bloc') && !dependencies.contains('get');
    if (!isBloc && !force) return null;
    return BlocProject._(root, yaml['name'] as String, dependencies);
  }

  /// 同 [find]，找不到时抛出说明原因的 [BlocCliException]。
  static BlocProject require(Directory start, {bool force = false}) =>
      find(start, force: force) ??
      (throw const BlocCliException('当前目录不在 Bloc 项目中（pubspec.yaml 需依赖 flutter_bloc 且未使用 get）。'
          '新项目用 cli create project:<名称> -t bloc，已有项目用 cli init -t bloc'));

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
    throw BlocCliException('$label 读取失败（需为 UTF-8 编码）: ${e.osError?.message ?? e.message}');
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
