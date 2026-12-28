import 'dart:io';

import 'package:path/path.dart' as p;

import '../cli_codegen/change_set.dart';
import '../cli_codegen/command_args.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/json_model.dart';
import '../cli_codegen/json_source.dart';
import '../cli_codegen/source_editor.dart';
import '../cli_create_project/templates.g.dart';
import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';

const _modelsDir = 'lib/models';
const _barrel = '$_modelsDir/models.dart';

/// `generate model[:<名称>] on <模块> with <文件.json> | from <网址>`：根据 JSON 生成模型。
///
/// 每个类写入 `lib/models/<模块>/` 下单独的文件，并在 models.dart 中导出。[fetch] 获取 `from`
/// 网址的内容；[runBuildRunner] 在写入后执行，不传时只提示要执行的命令。
/// 生成成功或用户取消覆盖时返回 true，[runBuildRunner] 失败时返回 false。
Future<bool> runGenerateModel(
  FlutterProject project,
  CommandArgs args, {
  Confirm confirm = askUser,
  FetchJson fetch = fetchJson,
  Future<bool> Function()? runBuildRunner,
}) async {
  args.rejectExtra();
  final source = JsonSource.parse(args);
  final name = args.name != null ? args.requireName('模型名') : source.defaultName();
  final module = args.on ?? name;
  final json = await source.load(fetch);
  final existing = _existingClasses(project, module, name);
  final path = '$_modelsDir/$module/$name.dart';
  final others = _otherCode(project.read(path) ?? '', pascalCase(name));
  if (others.isNotEmpty) {
    final first = RegExp(r'^[^{=;(]+').stringMatch(others)?.trim() ?? '其他代码';
    throw CliException('$path 中还有 $first，重新生成会丢失。请先移到单独的文件，或换一个模型名');
  }
  final directory = Directory(project.file('$_modelsDir/$module').path);
  final result = generateModels(
    json,
    name: name,
    existing: existing,
    files: {
      if (directory.existsSync())
        for (final f in directory.listSync()) p.basename(f.path),
    },
    explicitNames: usesFieldRename(project),
  );

  final changes = ChangeSet(project);
  final exports = <(String, String)>[]; // (分组, 路径)
  for (final file in result.files) {
    changes.create('$_modelsDir/$module/${file.fileName}', file.source);
    exports.add((module, '$module/${file.fileName}'));
  }
  for (final converter in result.converters) {
    if (existing[converter] case final e?) {
      exports.add(('converters', p.posix.normalize(p.posix.join(module, e.uri))));
    } else {
      final path = 'converters/${snakeCase(converter)}.dart';
      if (project.exists('$_modelsDir/$path')) {
        throw CliException('$_modelsDir/$path 已存在，但其中没有 $converter。'
            '请在其中添加该类，或把文件改为与其中的类对应的名称');
      }
      changes.create('$_modelsDir/$path', _converterSource(converter));
      exports.add(('converters', path));
    }
  }
  if (!changes.exists(_barrel)) {
    changes.create(
        _barrel,
        "// 业务层统一 import '${project.packageUri(_barrel)}';\n"
        '// 不要 export *.g.dart 文件；新增模型后记得在此追加 export。\n');
  }
  changes.edit(
    _barrel,
    (source) => exports.fold<String>(source, (s, e) => addExport(s, e.$2, section: e.$1)),
    manualStep: [for (final (_, path) in exports) "export '$path';"].join('\n'),
  );

  result.notes.forEach(logInfo);
  if (!changes.apply(confirm: confirm)) return true;

  warnMissingModelDependencies(project);
  if (runBuildRunner != null) return runBuildRunner();
  logInfo('请执行以下命令生成 *.g.dart：');
  logInfo('  ${project.exists('.fvmrc') ? 'fvm ' : ''}'
      'dart run build_runner build --delete-conflicting-outputs');
  return true;
}

/// `lib/models/` 下已声明的类型，不含生成文件；[module]、[name] 为要生成的模型。
Map<String, ExistingClass> _existingClasses(FlutterProject project, String module, String name) {
  final root = Directory(project.file(_modelsDir).path);
  if (!root.existsSync()) return const {};
  final paths = [
    for (final f in root.listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'))
        p.posix.joinAll(p.split(p.relative(f.path, from: root.path))),
  ]..sort();
  final sources = {for (final path in paths) path: project.read('$_modelsDir/$path')!};
  final owned = _ownedFiles(sources, '$module/$name.dart', pascalCase(name));

  final declaration = RegExp(r'^(?:\w+ +)*?(class|enum|mixin|typedef|extension type) +(\w+)(<)?',
      multiLine: true);
  final result = <String, ExistingClass>{};
  // 嵌套类型必须能被 json_serializable 解析：响应模型需要 fromJson，请求模型只需要 toJson
  final method = RegExp(isRequestModel(name) ? r'\btoJson\b' : r'\bfromJson\b');
  for (final MapEntry(key: path, value: source) in sources.entries) {
    final code = maskSource(source);
    for (final m in declaration.allMatches(code)) {
      result[m[2]!] = (
        uri: p.posix.relative(path, from: module),
        reusable: m[1] == 'class' && m[3] == null && code.contains(method),
        // 用户在同一个文件里加了别的代码时不重新生成
        owned: owned.contains(path) && _otherCode(source, m[2]!).isEmpty,
      );
    }
  }
  return result;
}

/// [source] 中除指令和类 [className] 以外的代码（注释和字符串已清空），没有时为空。
String _otherCode(String source, String className) {
  var code = maskSource(source);
  if (classBody(source, className) case (final open, final close)?) {
    final declaration = RegExp('(?:@\\w+(?:\\((?:[^()]|\\([^()]*\\))*\\))?\\s*)*(?:\\w+ +)*class\\s+$className\\b[^{;]*\$');
    code = code.substring(0, open).replaceFirst(declaration, '') + code.substring(close + 1);
  }
  return code
      .replaceAll(RegExp(r'^(?:import|export|part|library)\b[^;]*;', multiLine: true), '')
      .trim();
}

/// [sources]（相对 `lib/models/` 的路径 → 源码）中，模型 [rootClass] 上次生成、且没有其他模型
/// 使用的嵌套模型文件。
Set<String> _ownedFiles(Map<String, String> sources, String rootPath, String rootClass) {
  final note = RegExp('^${RegExp.escape(nestedModelNote(rootClass))}\$', multiLine: true);
  final owned = {
    for (final MapEntry(key: path, value: source) in sources.entries)
      if (p.posix.dirname(path) == p.posix.dirname(rootPath) &&
          path != rootPath &&
          note.hasMatch(source))
        path,
  };
  final code = {
    for (final MapEntry(key: path, value: source) in sources.entries) path: maskSource(source),
  };
  // 其他模型可能直接导入，也可能通过 models.dart 使用，因此按类名查找
  bool shared(String path) {
    final className = pascalCase(p.posix.basenameWithoutExtension(path));
    final usage = RegExp('\\b$className\\b');
    return code.entries.any(
        (e) => e.key != rootPath && !owned.contains(e.key) && usage.hasMatch(e.value));
  }

  // 去掉一个文件后，它引用的文件也可能不再属于 rootClass
  for (var before = -1; before != owned.length;) {
    before = owned.length;
    owned.removeWhere(shared);
  }
  return owned;
}

/// 转换器源码：与项目模板相同，模板中没有的毫秒时间戳转换器在这里定义。
String _converterSource(String converter) =>
    projectTemplates['bloc']!['$_modelsDir/converters/${snakeCase(converter)}.dart'] ??
    _millisTimestampConverter;

const _millisTimestampConverter = r'''
import 'package:json_annotation/json_annotation.dart';

/// 毫秒级时间戳 ↔ DateTime
class MillisTimestampConverter implements JsonConverter<DateTime?, Object?> {
  const MillisTimestampConverter();

  @override
  DateTime? fromJson(Object? json) {
    final milliseconds = json is num ? json.toInt() : int.tryParse('$json');
    if (milliseconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  @override
  int? toJson(DateTime? object) => object?.millisecondsSinceEpoch;
}
''';
