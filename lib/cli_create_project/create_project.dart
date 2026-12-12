import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml_edit/yaml_edit.dart';

import '../utils/cli_confirm.dart';
import '../utils/cli_load_template_util.dart';
import '../utils/cli_log_until.dart';
import '../utils/cli_select.dart';
import 'project_type.dart';
import 'template_renderer.dart';
import 'templates.g.dart';

/// `cli create project` 的选项。
class ProjectOptions {
  const ProjectOptions({
    required this.name,
    required this.type,
    this.org = 'com.example',
    this.flutter,
    this.db = true,
    this.pub = true,
  });

  final String name;
  final ProjectType type;
  final String org;

  /// 用户通过 --flutter 指定的命令，如 `/path/to/flutter` 或 `fvm flutter`；null 时自动查找。
  final String? flutter;

  /// 生成本地数据库（Isar），Bloc 不受影响。
  final bool db;

  /// 生成后执行 pub get / gen-l10n / build_runner。
  final bool pub;

  bool get useDb => db && type.supportsDatabase;
}

/// 执行外部命令，便于测试替换。
abstract interface class CommandRunner {
  /// 输出直接打印到终端，返回退出码。
  Future<int> run(String executable, List<String> arguments, {String? workingDirectory});

  /// 捕获标准输出，失败时返回 null。
  Future<String?> capture(String executable, List<String> arguments, {String? workingDirectory});
}

class SystemCommandRunner implements CommandRunner {
  const SystemCommandRunner();

  @override
  Future<int> run(String executable, List<String> arguments, {String? workingDirectory}) async {
    try {
      final process = await Process.start(executable, arguments,
          workingDirectory: workingDirectory,
          mode: ProcessStartMode.inheritStdio,
          runInShell: Platform.isWindows);
      return await process.exitCode;
    } on ProcessException catch (e) {
      logError('无法执行 $executable: ${e.message}');
      return -1;
    }
  }

  @override
  Future<String?> capture(String executable, List<String> arguments,
      {String? workingDirectory}) async {
    try {
      final result = await Process.run(executable, arguments,
          workingDirectory: workingDirectory, runInShell: Platform.isWindows);
      return result.exitCode == 0 ? result.stdout as String : null;
    } on ProcessException {
      return null;
    }
  }
}

/// 解析出的 Flutter / Dart 命令（可能带前缀参数，如 `fvm flutter`）。
class FlutterCommand {
  const FlutterCommand(this.flutter, this.dart);

  final List<String> flutter;
  final List<String> dart;

  String get display => flutter.join(' ');
}

/// 在 PATH 中查找可执行文件，找不到返回 null。
String? findExecutable(String name, {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final separator = Platform.isWindows ? ';' : ':';
  final extensions = Platform.isWindows ? ['.bat', '.exe', '.cmd', ''] : [''];
  for (final dir in (env['PATH'] ?? '').split(separator)) {
    if (dir.isEmpty) continue;
    for (final ext in extensions) {
      final candidate = p.join(dir, '$name$ext');
      if (File(candidate).existsSync()) return candidate;
    }
  }
  return null;
}

/// 确定使用的 Flutter 命令：--flutter 指定 > PATH 中的 fvm > PATH 中的 flutter。
///
/// --flutter 的值是已存在的文件时整体作为可执行文件（路径可含空格），否则按空白拆成
/// 命令加前缀参数（如 `fvm flutter`）。dart 优先取同一 Flutter SDK 中的 dart。
FlutterCommand? resolveFlutterCommand(
  String? override, {
  String? Function(String name) which = findExecutable,
  Map<String, String>? environment,
}) {
  final env = environment ?? Platform.environment;
  if (override != null && override.trim().isNotEmpty) {
    final value = _expandHome(override.trim(), env);
    final candidates = [
      value,
      if (Platform.isWindows) ...['$value.bat', '$value.exe']
    ];
    for (final file in candidates) {
      if (File(file).existsSync()) return FlutterCommand([file], [_dartBeside(file) ?? 'dart']);
    }
    final parts = value.split(RegExp(r'\s+'));
    // 像路径却不存在（拼错或漏了扩展名）时不再拆分，交给调用方报“路径不存在”
    if (_looksLikePath(parts.first) && !File(parts.first).existsSync()) return null;
    if (parts.length > 1) {
      // 如 `fvm flutter`：dart 命令把最后一段换成 dart
      return FlutterCommand(parts, [...parts.sublist(0, parts.length - 1), 'dart']);
    }
    // 单个命令名（如 flutter）：到 PATH 中找，以便取同一 SDK 的 dart
    final found = which(value);
    final dart = (found != null ? _dartBeside(found) : null) ?? 'dart';
    return FlutterCommand([value], [dart]);
  }
  if (which('fvm') != null) {
    return const FlutterCommand(['fvm', 'flutter'], ['fvm', 'dart']);
  }
  final flutter = which('flutter');
  if (flutter != null) {
    final dart = _dartBeside(flutter) ?? which('dart') ?? 'dart';
    return FlutterCommand([flutter], [dart]);
  }
  return null;
}

bool _looksLikePath(String value) => value.contains('/') || value.contains(r'\');

String _expandHome(String value, Map<String, String> env) {
  final home = env['HOME'] ?? env['USERPROFILE'];
  if (home == null || !(value == '~' || value.startsWith('~/'))) return value;
  return home + value.substring(1);
}

/// 与 flutter 同目录的 dart（先解析软链接，如 Homebrew 的 /opt/homebrew/bin/flutter）。
String? _dartBeside(String flutter) {
  var path = flutter;
  try {
    path = File(flutter).resolveSymbolicLinksSync();
  } on FileSystemException {
    // 文件不存在时按原路径查找
  }
  final dart = p.join(p.dirname(path), Platform.isWindows ? 'dart.bat' : 'dart');
  return p.dirname(path) != '.' && File(dart).existsSync() ? dart : null;
}

/// 检查生成目录：已存在且非空时返回错误信息，否则返回 null。
String? projectDirectoryError(String name, {String? workingDirectory}) {
  final dir = Directory(p.join(workingDirectory ?? Directory.current.path, name));
  final type = FileSystemEntity.typeSync(dir.path);
  if (type == FileSystemEntityType.notFound) return null;
  if (type == FileSystemEntityType.directory && dir.listSync().isEmpty) return null;
  return '目标目录已存在且不为空: ${dir.path}\n为避免覆盖已有内容，请换一个项目名或先移走该目录';
}

final _releaseVersion = RegExp(r'^\d+\.\d+\.\d+$');

/// 写入 `.fvmrc` 的版本名；只有能确认该版本已装在 fvm 中时才返回，否则返回 null。
///
/// - flutter 位于 fvm 缓存的 `versions/<名称>/bin/` 下：使用该名称；
/// - 通过 `fvm flutter` 调用：正式版号且 `<FVM_CACHE_PATH 或 ~/fvm>/versions/<版本>` 存在时使用。
String? fvmVersionFor(FlutterCommand command, String? frameworkVersion,
    {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final executable = command.flutter.first;
  if (p.basenameWithoutExtension(executable) == 'fvm') {
    if (frameworkVersion == null || !_releaseVersion.hasMatch(frameworkVersion)) return null;
    final home = env['HOME'] ?? env['USERPROFILE'];
    final cache = env['FVM_CACHE_PATH'] ?? (home == null ? null : p.join(home, 'fvm'));
    if (cache == null) return null;
    return Directory(p.join(cache, 'versions', frameworkVersion)).existsSync()
        ? frameworkVersion
        : null;
  }
  if (command.flutter.length != 1 || !File(executable).existsSync()) return null;
  final bin = p.dirname(File(executable).resolveSymbolicLinksSync());
  final versionDir = p.dirname(bin);
  if (p.basename(bin) == 'bin' && p.basename(p.dirname(versionDir)) == 'versions') {
    return p.basename(versionDir);
  }
  return null;
}

/// 交互选择项目类型；读不到输入时抛出提示使用 --type 的 [InputRequired]。
ProjectType selectProjectType({Select select = askChoice}) {
  try {
    final index = select(
      '请选择 Flutter 项目类型：',
      [for (final t in ProjectType.values) '${t.label.padRight(8)} ${t.description}'],
    );
    return ProjectType.values[index];
  } on InputRequired {
    throw const InputRequired('非交互环境请用 -t/--type 指定项目类型：getx | bloc | riverpod');
  }
}

/// 生成 Flutter 项目；成功返回 true。
Future<bool> createProject(
  ProjectOptions options, {
  CommandRunner runner = const SystemCommandRunner(),
  String? workingDirectory,
  String? Function(String name) which = findExecutable,
  Map<String, String>? environment,
}) async {
  final cwd = workingDirectory ?? Directory.current.path;
  final projectDir = Directory(p.join(cwd, options.name));
  final type = options.type;

  final templates = projectTemplates[type.name];
  if (templates == null) {
    logError('缺少 ${type.label} 模板，请重新执行 dart run tool/bundle_templates.dart');
    return false;
  }

  final dirError = projectDirectoryError(options.name, workingDirectory: cwd);
  if (dirError != null) {
    dirError.split('\n').forEach(logError);
    return false;
  }

  final command = resolveFlutterCommand(options.flutter, which: which, environment: environment);
  if (command == null) {
    if (options.flutter != null) {
      logError('--flutter 指定的 Flutter 不存在: ${options.flutter}');
    } else {
      logError(
          '未找到 fvm 或 flutter 命令，请用 --flutter 指定，如 --flutter ~/fvm/versions/3.41.6/bin/flutter');
    }
    return false;
  }

  Future<bool> step(String title, List<String> cmd, List<String> args, {String? dir}) async {
    logInfo('$title: ${[...cmd, ...args].join(' ')}');
    final code = await runner.run(cmd.first, [...cmd.skip(1), ...args], workingDirectory: dir);
    if (code != 0) logError('$title 失败（退出码 $code）');
    return code == 0;
  }

  logInfo('生成 ${type.label} 项目 ${options.name}（Flutter: ${command.display}，'
      '本地数据库: ${type.supportsDatabase ? (options.useDb ? '是' : '否') : 'hive_ce'}）');

  final flutterVersion = await _flutterVersion(runner, command);

  // 1. flutter create
  if (!await step(
      '创建 Flutter 工程',
      command.flutter,
      [
        'create',
        '--org',
        options.org,
        '--project-name',
        options.name,
        '--platforms',
        'android,ios',
        options.name,
      ],
      dir: cwd)) {
    return false;
  }

  // 2. 写入模板文件。目录是刚由 flutter create 生成的，先删掉要替换的示例文件
  //    （main.dart、widget_test.dart、README.md 等），避免出现“文件已存在”的提示
  final rendered = renderTemplates(templates, projectName: options.name, db: options.useDb);
  for (final path in rendered.keys) {
    final file = File(p.join(projectDir.path, path));
    if (file.existsSync()) file.deleteSync();
  }
  final ok = await writeTemplates(
    {for (final path in rendered.keys) p.join(projectDir.path, path): path},
    '',
    loader: (template, _) async => rendered[template],
    confirm: alwaysYes,
  );
  if (!ok) return false;

  // 3. pubspec.yaml、.gitignore
  try {
    _updatePubspec(File(p.join(projectDir.path, 'pubspec.yaml')), options);
    _appendGitignore(File(p.join(projectDir.path, '.gitignore')));
  } on Exception catch (e) {
    logError('更新项目配置失败: $e');
    return false;
  }
  logSuccess('✅ 已更新 pubspec.yaml、.gitignore');

  // 4. 依赖与代码生成
  final pubSteps = <(String, List<String>, List<String>)>[
    ('安装依赖', command.flutter, ['pub', 'get']),
    if (type.usesGenL10n) ('生成国际化代码', command.flutter, ['gen-l10n']),
    ('生成 *.g.dart', command.dart, ['run', 'build_runner', 'build']),
  ];
  String format((String, List<String>, List<String>) s) => [...s.$2, ...s.$3].join(' ');

  if (!options.pub) {
    logWarning('已跳过依赖安装和代码生成（--no-pub），请在项目目录执行：');
    for (final s in pubSteps) {
      logWarning('  ${format(s)}');
    }
  } else {
    for (var i = 0; i < pubSteps.length; i++) {
      final (title, cmd, args) = pubSteps[i];
      if (!await step(title, cmd, args, dir: projectDir.path)) {
        logError('项目文件已生成在 ${projectDir.path}，请修复问题后在该目录继续执行：');
        for (final s in pubSteps.skip(i)) {
          logError('  ${format(s)}');
        }
        return false;
      }
    }
  }

  // 5. .fvmrc 放在最后写，且只写 fvm 中确实装有的版本，避免之后的 fvm 命令要求安装或失败
  final fvmVersion = fvmVersionFor(command, flutterVersion, environment: environment);
  if (fvmVersion != null) {
    File(p.join(projectDir.path, '.fvmrc')).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert({'flutter': fvmVersion})}\n');
    logSuccess('✅ 已写入 .fvmrc（Flutter $fvmVersion）');
  } else {
    logInfo('未写入 .fvmrc：无法确认 fvm 中装有当前 Flutter${flutterVersion != null ? ' $flutterVersion' : ''}，'
        '如需锁定版本请在项目内执行 fvm use <版本>');
  }

  _printNextSteps(options, command);
  return true;
}

Future<String?> _flutterVersion(CommandRunner runner, FlutterCommand command) async {
  final output = await runner
      .capture(command.flutter.first, [...command.flutter.skip(1), '--version', '--machine']);
  if (output == null) return null;
  try {
    final start = output.indexOf('{');
    if (start < 0) return null;
    final json = jsonDecode(output.substring(start));
    if (json is! Map) return null;
    final version = json['frameworkVersion'];
    return version is String ? version : null;
  } on FormatException {
    return null;
  }
}

void _updatePubspec(File file, ProjectOptions options) {
  final editor = YamlEditor(file.readAsStringSync());
  void setAll(String section, Map<String, Object> deps) {
    for (final MapEntry(key: name, value: constraint) in deps.entries) {
      editor.update([section, name], constraint);
    }
  }

  setAll('dependencies', projectDependencies(options.type, db: options.db));
  setAll('dev_dependencies', projectDevDependencies(options.type, db: options.db));
  editor.update(['flutter', 'assets'], ['assets/images/', 'assets/icons/']);
  if (options.type.usesGenL10n) {
    editor.update(['flutter', 'generate'], true);
  }
  file.writeAsStringSync(editor.toString());
}

const _gitignoreBlock = '''

# 环境变量与签名文件（规范要求不提交）
.env.*
*.jks
*.keystore
*.p12
*.mobileprovision

# fvm
.fvm/
''';

void _appendGitignore(File file) {
  final current = file.existsSync() ? file.readAsStringSync() : '';
  if (current.contains('.env.*')) return;
  file.writeAsStringSync('${current.trimRight()}\n$_gitignoreBlock');
}

void _printNextSteps(ProjectOptions options, FlutterCommand command) {
  final run = '${command.display} run --dart-define-from-file=.env.dev.json';
  logSuccess('🎉 ${options.type.label} 项目已生成: ${options.name}');
  logInfo('下一步：');
  logInfo('  cd ${options.name}');
  logInfo('  $run');
  logInfo('目录与分层约定见项目内 README.md 和 AGENTS.md');
}
