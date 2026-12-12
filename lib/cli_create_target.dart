import 'cli_create_project/project_type.dart';

/// `create` 子命令解析后的目标：页面、common 目录或 Flutter 项目。
class CreateTarget {
  final String? pageName;
  final String? projectName;
  final bool isCommon;

  const CreateTarget.page(String this.pageName)
      : projectName = null,
        isCommon = false;

  const CreateTarget.common()
      : pageName = null,
        projectName = null,
        isCommon = true;

  const CreateTarget.project(String this.projectName)
      : pageName = null,
        isCommon = false;

  bool get isProject => projectName != null;
}

final _namePattern = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');

/// Dart 保留字与 Flutter 不允许的项目名
const _reservedProjectNames = {
  'abstract', 'as', 'assert', 'async', 'await', 'base', 'break', 'case', 'catch',
  'class', 'const', 'continue', 'covariant', 'default', 'deferred', 'do',
  'dynamic', 'else', 'enum', 'export', 'extends', 'extension', 'external',
  'factory', 'false', 'final', 'finally', 'for', 'function', 'get', 'hide', 'if',
  'implements', 'import', 'in', 'interface', 'is', 'late', 'library', 'mixin',
  'new', 'null', 'of', 'on', 'operator', 'part', 'required', 'rethrow', 'return',
  'sealed', 'set', 'show', 'static', 'super', 'switch', 'sync', 'this', 'throw',
  'true', 'try', 'type', 'typedef', 'var', 'void', 'when', 'while', 'with',
  'yield', 'flutter', 'flutter_test', 'test',
};

/// 生成的项目会依赖的包：项目名与之相同时 pub get 会因“依赖自身”失败
final Set<String> _dependencyNames = {
  for (final type in ProjectType.values) ...[
    ...projectDependencies(type, db: true).keys,
    ...projectDevDependencies(type, db: true).keys,
  ],
};

/// 解析 `create` 的参数，支持：
/// `page:name`、`common`、`project:name`、`--page name`、`--common`、`--project name`。
/// 参数缺失、未知、冲突或名称不合法时抛出 [FormatException]。
CreateTarget resolveCreateTarget({
  String? page,
  bool common = false,
  String? project,
  List<String> rest = const [],
}) {
  var pageName = page;
  var projectName = project;
  var isCommon = common;

  for (final arg in rest) {
    if (arg == 'common') {
      isCommon = true;
    } else if (arg.startsWith('page:') && pageName == null) {
      pageName = arg.substring('page:'.length);
    } else if (arg.startsWith('project:') && projectName == null) {
      projectName = arg.substring('project:'.length);
    } else {
      throw FormatException('无法识别的参数: $arg');
    }
  }

  final selected = [pageName != null, isCommon, projectName != null].where((e) => e).length;
  if (selected > 1) {
    throw const FormatException('page、common、project 只能选一个，请分开执行。');
  }
  if (isCommon) return const CreateTarget.common();
  if (projectName != null) {
    if (!_namePattern.hasMatch(projectName)) {
      throw FormatException('项目名不合法: "$projectName"，请使用小写蛇形命名，如 my_app');
    }
    if (_reservedProjectNames.contains(projectName)) {
      throw FormatException('项目名不能使用保留字: "$projectName"');
    }
    if (_dependencyNames.contains(projectName)) {
      throw FormatException('项目名不能与生成项目依赖的包同名: "$projectName"');
    }
    return CreateTarget.project(projectName);
  }
  if (pageName == null) {
    throw const FormatException('请指定要创建的内容：page:<页面名>、common 或 project:<项目名>');
  }
  if (!_namePattern.hasMatch(pageName)) {
    throw FormatException('页面名不合法: "$pageName"，请使用小写蛇形命名，如 zt_home');
  }
  return CreateTarget.page(pageName);
}
