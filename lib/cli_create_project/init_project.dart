import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../cli_codegen/change_set.dart';
import '../cli_codegen/flutter_project.dart';
import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import 'create_project.dart';
import 'project_type.dart';
import 'sample_lines.dart';
import 'template_renderer.dart';
import 'templates.g.dart';

/// 各项目类型的状态管理包，用于发现与目标类型冲突的项目。
const _statePackages = {
  ProjectType.getx: ['get'],
  ProjectType.bloc: ['flutter_bloc', 'bloc'],
  ProjectType.riverpod: ['flutter_riverpod', 'hooks_riverpod', 'riverpod'],
};

/// 已有时保留用户内容、不用模板覆盖的文件。环境变量文件通常不在 git 中，覆盖后无法找回。
const _keptFiles = {..._docs, '.env.dev.json', '.env.prod.json'};
const _docs = {'README.md', 'AGENTS.md'};

/// `flutter create` 自带、模板代码同样需要的依赖；已有项目可能删掉了它们。
const _flutterSdk = {'sdk': 'flutter'};
const _baseDependencies = {'flutter': _flutterSdk};
const _baseDevDependencies = {'flutter_test': _flutterSdk, 'flutter_lints': '^6.0.0'};

/// 把 [directory]（默认当前目录）中已有的 Flutter 项目改造成 [type] 对应的规范结构。
///
/// 只新增缺少的文件和依赖；与模板不同的已有文件统一确认一次，拒绝时不做任何修改。
/// 成功或用户取消时返回 true；目录或项目不符合要求时抛出 [CliException]。
Future<bool> initProject({
  required ProjectType type,
  Directory? directory,
  String? flutter,
  bool db = true,
  bool pub = true,
  Confirm confirm = askUser,
  CommandRunner runner = const SystemCommandRunner(),
  String? Function(String name) which = findExecutable,
  Map<String, String>? environment,
}) async {
  final project = _requireFlutterRoot(directory ?? Directory.current, type);
  final root = project.root.path;
  final options = ProjectOptions(
      name: project.packageName, type: type, flutter: flutter, db: db, pub: pub);

  final command = findFlutterOrLog(flutter, which: which, environment: environment);
  if (command == null) return false;

  logInfo('按 ${type.label} 规范初始化项目 ${options.name}（Flutter: ${command.display}）');

  final changes = ChangeSet(project);
  final templates =
      renderTemplates(projectTemplates[type.name]!, projectName: options.name, db: options.useDb);
  for (final MapEntry(key: path, value: content) in templates.entries) {
    if (_keptFiles.contains(path) && project.exists(path)) {
      logInfo('保留已有的 $path');
      continue;
    }
    final current = project.read(path);
    if (current == content) continue;
    if (current != null && _isUntouchedSample(project, path, current)) {
      changes.edit(path, (_) => content, manualStep: ''); // 没有用户内容，不需要确认
    } else {
      changes.create(path, content);
    }
  }

  final dependencies = {..._baseDependencies, ...projectDependencies(type, db: db)};
  final devDependencies = {..._baseDevDependencies, ...projectDevDependencies(type, db: db)};
  final keptConstraints = _differentConstraints(project, {...devDependencies, ...dependencies});
  final misplaced = _onlyDevDependencies(project, dependencies.keys);
  changes.edit(
    'pubspec.yaml',
    (source) => mergePubspec(
      source,
      dependencies: dependencies,
      devDependencies: devDependencies,
      generateL10n: type.usesGenL10n,
    ),
    manualStep: '',
  );
  if (project.exists('.gitignore')) {
    changes.edit('.gitignore', appendGitignore, manualStep: '');
  } else {
    changes.create('.gitignore', appendGitignore(''));
  }

  if (!changes.apply(confirm: confirm)) return true;
  if (keptConstraints.isNotEmpty) {
    logWarning('以下依赖保留了项目原有的版本，如与生成的代码不兼容请自行升级：');
    keptConstraints.forEach(logWarning);
  }
  if (misplaced.isNotEmpty) {
    logWarning('lib/ 中的代码用到了 ${misplaced.join('、')}，请在 pubspec.yaml 中把它从 dev_dependencies 移到 dependencies');
  }

  if (!await installAndGenerate(options, command, root, runner)) return false;

  if (!project.exists('.fvmrc') && !project.exists('.fvm/fvm_config.json')) {
    final version = await flutterVersion(runner, command, workingDirectory: root);
    writeFvmrc(root, command, version, environment: environment);
  }

  logSuccess('🎉 已按 ${type.label} 规范初始化项目: ${options.name}');
  logInfo('下一步：');
  logInfo('  ${command.display} run --dart-define-from-file=.env.dev.json');
  logInfo('lib/ 下原有的其他文件没有改动，请按规范自行迁移或删除');
  final docs = _docs.where(changes.contents.containsKey).join(' 和 ');
  if (docs.isNotEmpty) logInfo('目录与分层约定见项目内 $docs');
  return true;
}

/// [directory] 必须就是 Flutter 项目的根目录（不向上查找），且没有使用其他类型的状态管理。
FlutterProject _requireFlutterRoot(Directory directory, ProjectType type) {
  final hasPubspec = File(p.join(directory.path, 'pubspec.yaml')).existsSync();
  final project = hasPubspec ? FlutterProject.find(directory) : null;
  if (project == null || !_usesFlutterSdk(project)) {
    throw CliException('不是 Flutter 项目的根目录（需要有依赖 flutter SDK 的 pubspec.yaml）: ${directory.path}\n'
        '已有项目请在根目录执行；新项目请用 cli create project:<名称> -t ${type.name}');
  }
  for (final MapEntry(key: other, value: packages) in _statePackages.entries) {
    if (other == type) continue;
    final used = packages.where(project.hasDependency);
    if (used.isEmpty) continue;
    throw CliException('项目已使用 ${used.join('、')}（${other.label}），不能按 ${type.label} 规范初始化。'
        '请改用 -t ${other.name}，或先从 pubspec.yaml 移除该依赖');
  }
  _requireDartSdk(project);
  return project;
}

/// json_serializable 生成的代码使用 null-aware elements，语言版本低于 3.8 时无法编译。
void _requireDartSdk(FlutterProject project) {
  final environment = _pubspec(project)['environment'];
  final constraint = environment is Map ? environment['sdk'] : null;
  final lower = RegExp(r'(?:\^|>=?|^)\s*(\d+)\.(\d+)').firstMatch('$constraint');
  if (lower != null) {
    final major = int.parse(lower[1]!), minor = int.parse(lower[2]!);
    if (major > 3 || major == 3 && minor >= 8) return;
  }
  throw CliException('生成的代码需要 Dart 3.8 以上，而 pubspec.yaml 的 environment.sdk 为 '
      '${constraint ?? '空'}。请改为 ^3.8.0 或更高（对应 Flutter 3.32 以上）后重试');
}

Map _pubspec(FlutterProject project) => loadYaml(project.read('pubspec.yaml')!) as Map;

bool _usesFlutterSdk(FlutterProject project) {
  final pubspec = _pubspec(project);
  return [
    for (final section in ['dependencies', 'dev_dependencies'])
      if (pubspec[section] case final Map deps) ...deps.values,
  ].any((d) => d is Map && d['sdk'] == 'flutter');
}

/// [names] 中只写在 dev_dependencies 里的包。
List<String> _onlyDevDependencies(FlutterProject project, Iterable<String> names) {
  final pubspec = _pubspec(project);
  final dependencies = pubspec['dependencies'], dev = pubspec['dev_dependencies'];
  return [
    for (final name in names)
      if (dev is Map && dev.containsKey(name))
        if (dependencies is! Map || !dependencies.containsKey(name)) name,
  ];
}

/// 项目中已有、且版本约束与 [wanted] 不同的依赖，用于提醒用户。
List<String> _differentConstraints(FlutterProject project, Map<String, Object> wanted) {
  final pubspec = _pubspec(project);
  final current = {
    for (final section in ['dev_dependencies', 'dependencies'])
      if (pubspec[section] case final Map deps) ...deps,
  };
  return [
    for (final MapEntry(key: name, value: constraint) in wanted.entries)
      if (constraint is String && constraint != 'any' && current.containsKey(name))
        if (current[name] != constraint) '  $name: ${current[name]}（模板为 $constraint）',
  ];
}

/// 文件是否仍是 `flutter create` 生成的内容，没有用户添加或改写的行（包括注释）。
bool _isUntouchedSample(FlutterProject project, String path, String source) {
  final known = sampleLines[path];
  if (known == null) return false;
  if (path == 'analysis_options.yaml') {
    // Flutter 3.47 起自带的排除目录：全部平台，或项目创建时选择的平台。其他内容是用户写的
    const platforms = ['android', 'ios', 'web', 'windows', 'macos', 'linux'];
    final created =
        platforms.where((dir) => Directory(p.join(project.root.path, dir)).existsSync());
    for (final dirs in [platforms, created]) {
      final excludes = [for (final dir in ['build', ...dirs]) '    - $dir/**\n'].join();
      source = source.replaceFirst('analyzer:\n  exclude:\n$excludes\n', '');
    }
  }
  return source
      .replaceAll('package:${project.packageName}/', 'package:{{projectName}}/')
      .split('\n')
      .every((line) => known.contains(line.trim()));
}
