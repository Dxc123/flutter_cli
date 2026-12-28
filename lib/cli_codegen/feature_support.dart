/// Bloc 与 Riverpod 的 `create` 命令共用的部分：重名检查、跨文件查找、import 和路由常量。
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import '../utils/cli_project_files.dart';
import 'change_set.dart';
import 'flutter_project.dart';
import 'library_names.dart';
import 'source_editor.dart';

/// 生成的类与 Flutter、常用依赖或 Dart SDK 中的类重名时，页面和路由表无法编译。
void rejectLibraryNames(String name, List<String> classNames, {Set<String>? names}) {
  for (final className in classNames) {
    if ((names ?? libraryNames).contains(className)) {
      throw FormatException('"$name" 对应的 $className 与 Flutter、常用依赖或 Dart SDK 中的类重名，请换一个名称，'
          '如 ${name}_info');
    }
  }
}

String kebabCase(String snake) => snake.replaceAll('_', '-');

bool isAbstractClass(String source, String type) =>
    classModifiers(source, type).any(const {'abstract', 'sealed', 'interface'}.contains);

/// 仓库新增方法后，`implements` 它的类也要补上，否则无法编译：[methods] 为方法名 → 重写的代码。
///
/// 测试中手写的 Fake 自动添加，lib 中的实现类提示手动添加；[except] 中的类不处理。[addImports] 在改动的
/// 文件中为添加的代码 code 导入用到的类。[declared] 是 [repository] 原来就有的方法，可能由父类实现，有父类或
/// mixin 的类不处理。
void addToImplementers(ChangeSet changes, String repository, Map<String, String> methods,
    {String Function(String source, String path, String code)? addImports,
    Set<String> except = const {},
    Set<String> declared = const {}}) {
  final declaration = RegExp(
      r'\bclass\s+(\w+)\b([^{;]*\bimplements\b[^{;]*\b' + repository + r'\b[^{;]*)\{');
  for (final path in filesMentioning(changes, repository)) {
    final source = changes.read(path)!;
    for (final match in declaration.allMatches(maskSource(source))) {
      final name = match[1]!;
      if (except.contains(name)) continue;
      // 继承 Fake / Mock 或自己实现了 noSuchMethod 的不需要逐个重写
      if (RegExp(r'\bextends\s+(?:\w+\s*\.\s*)?(?:Fake|Mock)\b').hasMatch(match[2]!) ||
          classHasMember(source, name, 'noSuchMethod')) {
        continue;
      }
      final mayInherit = RegExp(r'\b(?:extends|with)\b').hasMatch(match[2]!) ||
          isAbstractClass(source, name);
      final code = [
        for (final MapEntry(key: method, value: code) in methods.entries)
          if (!(mayInherit && declared.contains(method)) && !classHasMember(source, name, method))
            code,
      ].join('\n\n');
      if (code.isEmpty) continue;
      changes.edit(path, (source) {
        if (path.startsWith('lib/')) return null;
        final result = appendToClass(source, name, code, blankLine: true);
        return result == null || addImports == null ? result : addImports(result, path, code);
      }, manualStep: '在 class $name 中添加:\n$code');
    }
  }
}

/// lib 和测试目录中出现过 [name] 的 Dart 文件（不含 mockito 生成的），路径相对项目根目录。
List<String> filesMentioning(ChangeSet changes, String name) {
  final root = changes.project.root.path;
  final word = RegExp('\\b$name\\b');
  return [
    for (final dir in ['lib', 'test', 'integration_test'])
      if (Directory(p.join(root, dir)) case final directory when directory.existsSync())
        for (final file in collectProjectFiles(directory,
            (path) => path.endsWith('.dart') && !path.endsWith('.mocks.dart'), dartSource: true))
          if (p.posix.joinAll(p.split(p.relative(file.path, from: root))) case final path
              when word.hasMatch(changes.read(path)!))
            path,
  ];
}

/// 类 [className] 中值为字符串字面量的常量：常量名 → 值，包括 `static const a = 'x', b = 'y';`。
Map<String, String> stringConstants(String source, String className) {
  final body = classBody(source, className);
  if (body == null) return const {};
  final masked = maskSource(source);
  return {
    for (final m in RegExp(r'''\b(\w+)\s*=\s*(['"])(.*?)\2''').allMatches(source))
      // 注释中的代码在 masked 中是空格
      if (m.start > body.$1 && m.end <= body.$2 && masked.startsWith(m[1]!, m.start)) m[1]!: m[3]!,
  };
}

/// 模块 [module] 中页面 [name] 的路由：与模块同名的为 /order，其余为 /order/detail（去掉与模块重复的前缀）。
String featureRoutePath(String module, String name) {
  final root = '/${kebabCase(module)}';
  if (name == module) return root;
  final rest = name.startsWith('${module}_') ? name.substring(module.length + 1) : name;
  return '$root/${kebabCase(rest)}';
}

/// 名称冲突时建议加上模块前缀，接在“请换一个名称”之后；已有前缀时为空。
String nameSuggestion(String module, String name) =>
    name == module || name.startsWith('${module}_') ? '' : '，如 ${module}_$name';

/// 带参数的 [pattern]（如 /user/:id）是否会匹配 [path]。
bool routeMatches(String pattern, String path) {
  final a = pattern.split('/'), b = path.split('/');
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!a[i].startsWith(':') && a[i] != b[i]) return false;
  }
  return true;
}

/// [from] 能用到的类型 [name]（不带前缀）在本项目哪个文件中声明，没有时返回 null。
///
/// [keyword] 为 import 时查找它导入的文件，为 export 时查找它导出的文件；包括这些文件再导出的文件和
/// part。[except] 中的文件不算。查找函数等其他声明时用 [declaration] 指定写法。
String? visibleDeclaration(FlutterProject project, String from, String name,
    {String keyword = 'import', Set<String> except = const {}, RegExp? declaration}) {
  final prefix = 'package:${project.packageName}/';
  declaration ??= RegExp('\\b(?:class|enum|mixin|typedef|extension\\s+type)\\s+$name\\b');
  final visited = {from};
  String? search(String file, Set<String> keywords) {
    final source = project.read(file) ?? '';
    for (final d in parseDirectives(source)) {
      if (!keywords.contains(d.keyword)) continue;
      final String path;
      if (d.uri.startsWith(prefix)) {
        path = 'lib/${d.uri.substring(prefix.length)}';
      } else if (d.uri.contains(':')) {
        continue;
      } else {
        path = p.posix.normalize(p.posix.join(p.posix.dirname(file), d.uri));
      }
      final combinators = source.substring(d.start, d.end);
      final shown = RegExp(r'\bshow\s+([^;]*?)(?:\bhide\b|;)').firstMatch(combinators)?[1];
      final hidden = RegExp(r'\bhide\s+([^;]*?)(?:\bshow\b|;)').firstMatch(combinators)?[1];
      final word = RegExp('\\b$name\\b');
      if (RegExp(r'\sas\s').hasMatch(combinators) ||
          shown != null && !word.hasMatch(shown) ||
          hidden != null && word.hasMatch(hidden) ||
          !visited.add(path)) {
        continue;
      }
      if (!except.contains(path) && declaration!.hasMatch(maskSource(project.read(path) ?? ''))) {
        return path;
      }
      if (search(path, const {'export', 'part'}) case final found?) return found;
    }
    return null;
  }

  return search(from, {keyword});
}

/// 在 [from] 的源码中导入项目内的 [path]；已用其他写法（package 或相对路径）导入时不重复添加。
///
/// [uri] 为要写入的形式，默认 package。
String importFile(FlutterProject project, String source,
        {required String from, required String path, String? uri}) =>
    addImport(source, uri ?? project.packageUri(path),
        packageName: project.packageName,
        aliases: [
          project.packageUri(path),
          p.posix.relative(path, from: p.posix.dirname(from)),
        ]);

/// 字符串常量声明，是否写类型与 [source] 中已有的常量一致。
String stringConstant(String source, String name, String value) {
  final typed = RegExp(r'\bstatic\s+const\s+String\s').hasMatch(maskSource(source));
  return "  static const ${typed ? 'String ' : ''}$name = '$value';";
}
