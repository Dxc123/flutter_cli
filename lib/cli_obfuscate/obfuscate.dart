import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../utils/cli_log_until.dart';
import '../utils/cli_project_files.dart';
import 'sensitive_words.dart';
import 'words_utils.dart';

const appConfigName = 'app_config.json';
const defaultApiDir = 'app/common/api';
const defaultSourceDir = 'lib';

const _scriptExtensions = {'.dart', '.kt', '.java'};
const _rootKeys = ['r_code_r', 'r_data_r', 'r_message_r', 'r_success_r'];

final _pathPattern = RegExp(r'''['"](/[^'"\r\n]+)['"]''');
// 前后不能紧挨字母或数字，否则会误匹配普通标识符，
// 如 Icons.star_border_rounded 里的 r_border_r
final _propPattern = RegExp('(?<![0-9a-zA-Z])v_[0-9a-zA-Z]+_v(?![0-9a-zA-Z])');
final _rootPattern = RegExp('(?<![0-9a-zA-Z])r_[0-9a-zA-Z]+_r(?![0-9a-zA-Z])');
final _placeholderPattern = RegExp(r'\{[^{}/]+\}');
final _skippedLinePattern = RegExp(r'^(//|(import|part)\b)');

/// 混淆流程中可预期的错误（配置缺失、映射未定义等）
class ObfuscateException implements Exception {
  final String message;
  const ObfuscateException(this.message);

  @override
  String toString() => message;
}

/// 生成或补全混淆配置；已有映射保持不变。
///
/// [sourceDir] 为扫描的源码目录，[configFile] 为配置文件，相对路径都以项目根目录为准；
/// 不传时分别是 lib 和源码目录下的 app_config.json。[apiDir] 的相对路径以源码目录为准。
/// [dryRun] 为 true 时只显示将写入的文件和新增数量，不写入文件，也不创建目录。
void generateObfuscateConfig({
  bool dryRun = false,
  String apiDir = defaultApiDir,
  String? sourceDir,
  String? configFile,
}) {
  final paths = _ObfuscatePaths.resolve(sourceDir: sourceDir, configFile: configFile);
  final isApiFile = _apiFileTest(paths, apiDir);

  final config = _readConfig(paths) ?? <String, dynamic>{};
  final pathMapping = _mapping(config, 'pathMapping', paths.configLabel);
  final propMapping = _mapping(config, 'propMapping', paths.configLabel);
  final rootMapping = _mapping(config, 'rootMapping', paths.configLabel);

  // 已混淆的路径不能再当作新接口，否则 apply 后再生成配置会二次混淆
  final obfuscatedPaths = pathMapping.values.toSet();
  final usedPaths = {...pathMapping.keys, ...obfuscatedPaths};
  final usedNames = {
    ...propMapping.keys,
    ...propMapping.values,
    ...rootMapping.values,
  };

  _warnSensitive({...pathMapping, ...propMapping, ...rootMapping});

  String newName() {
    while (true) {
      final name = WordsUtils.words(Random().nextInt(100) < 80 ? 2 : 3);
      if (isSensitiveName(name)) continue;
      if (usedNames.add(name)) return name;
    }
  }

  String newPath(String source) {
    // 保留 {id} 这类占位符，否则运行时无法替换路径参数
    final suffix =
        _placeholderPattern.allMatches(source).map((m) => '/${m[0]}').join();
    while (true) {
      final roll = Random().nextInt(100);
      final count = roll < 10 ? 1 : (roll < 80 ? 2 : 3);
      final path = '/${WordsUtils.wordsJoin(count, '/')}$suffix';
      if (isSensitiveName(path)) continue;
      if (usedPaths.add(path)) return path;
    }
  }

  for (final file in _scriptFiles(paths)) {
    final collectPaths = isApiFile(file);
    for (final line in file.readAsLinesSync().where(_isCodeLine)) {
      if (collectPaths) {
        for (final match in _pathPattern.allMatches(line)) {
          if (obfuscatedPaths.contains(match[1])) continue;
          pathMapping.putIfAbsent(match[1]!, () => newPath(match[1]!));
        }
      }
      for (final match in _propPattern.allMatches(line)) {
        propMapping.putIfAbsent(match[0]!, newName);
      }
      for (final match in _rootPattern.allMatches(line)) {
        rootMapping.putIfAbsent(match[0]!, newName);
      }
    }
  }
  for (final key in _rootKeys) {
    if (rootMapping[key]?.isNotEmpty != true) rootMapping[key] = newName();
  }

  final group = config['packageGroup'];
  final output = {
    'packageGroup': group is String && group.isNotEmpty ? group : _defaultGroup(paths.root),
    'pathMapping': pathMapping,
    'propMapping': propMapping,
    'rootMapping': rootMapping,
  };
  final file = File(paths.configFile);
  final content = '${const JsonEncoder.withIndent('  ').convert(output)}\n';
  if (dryRun) {
    int added(String key, Map<String, String> mapping) {
      final old = _mapping(config, key, paths.configLabel);
      return mapping.keys.where((k) => old[k] != mapping[k]).length;
    }

    final action = !file.existsSync()
        ? '将新建'
        : (file.readAsStringSync() == content ? '内容不变，无需更新' : '将更新');
    logInfo('$action: ${file.path}');
    logInfo('新增接口 ${added('pathMapping', pathMapping)} 个，'
        '属性 ${added('propMapping', propMapping)} 个，'
        '根参数 ${added('rootMapping', rootMapping)} 个');
    logSuccess('✅ 预览完成，未写入任何文件；新增项的混淆词在正式执行时随机生成');
    return;
  }
  _writeAll({file: content});
  logSuccess('✅ 已生成 ${file.path}：接口 ${pathMapping.length} 个，'
      '属性 ${propMapping.length} 个，根参数 ${rootMapping.length} 个');
}

/// 按混淆配置替换接口地址和模型属性；路径参数同 [generateObfuscateConfig]。
///
/// 先计算全部结果再写入，存在未定义的映射时不会改动任何文件。
/// 返回需要修改的文件数。
int applyObfuscation({bool dryRun = false, String? sourceDir, String? configFile}) {
  final paths = _ObfuscatePaths.resolve(sourceDir: sourceDir, configFile: configFile);
  final config = _readConfig(paths);
  if (config == null) {
    throw ObfuscateException('未找到 ${paths.configLabel}，${paths.runConfigHint}');
  }
  final pathMapping = _mapping(config, 'pathMapping', paths.configLabel);
  final propMapping = _mapping(config, 'propMapping', paths.configLabel);
  final rootMapping = _mapping(config, 'rootMapping', paths.configLabel);

  final missing = <String>{};
  final changes = <File, String>{};

  for (final file in _scriptFiles(paths)) {
    final source = file.readAsStringSync();
    final updated = source.split('\n').map((line) {
      if (!_isCodeLine(line)) return line;
      return line
          .replaceAllMapped(_pathPattern, (m) {
            final target = pathMapping[m[1]!];
            return target == null ? m[0]! : m[0]!.replaceFirst(m[1]!, target);
          })
          .replaceAllMapped(_propPattern, (m) => _lookup(m[0]!, propMapping, missing))
          .replaceAllMapped(_rootPattern, (m) => _lookup(m[0]!, rootMapping, missing));
    }).join('\n');
    if (updated != source) changes[file] = updated;
  }

  if (missing.isNotEmpty) {
    throw ObfuscateException(
        '以下属性没有映射，未修改任何文件，${paths.runConfigHint}:\n${missing.join('\n')}');
  }

  if (!dryRun) _writeAll(changes);
  for (final file in changes.keys) {
    logInfo('${dryRun ? '将修改' : '✏️ 已修改'}: ${file.path}');
  }
  logSuccess(dryRun ? '✅ 预览完成，将修改 ${changes.length} 个文件' : '✅ 混淆完成，共修改 ${changes.length} 个文件');
  return changes.length;
}

/// 已有映射可能已与服务端对接，只提示不自动修改。
void _warnSensitive(Map<String, String> mapping) {
  final lines = <String>[];
  mapping.forEach((key, value) {
    final hits = sensitiveHits(value);
    if (hits.isNotEmpty) lines.add('  $key -> $value (${hits.join(', ')})');
  });
  if (lines.isEmpty) return;
  logWarning('⚠️ 以下已有映射包含 Apple 审核敏感词，未自动修改；'
      '如需替换，请删除对应条目后重新运行 cli obfuscate config，并同步服务端:\n'
      '${lines.join('\n')}');
}

String _lookup(String key, Map<String, String> mapping, Set<String> missing) {
  final value = mapping[key];
  if (value == null) missing.add(key);
  return value ?? key;
}

bool _isCodeLine(String line) => !_skippedLinePattern.hasMatch(line.trim());

String _projectRoot() {
  final root = findProjectRoot(Directory.current);
  if (!File(p.join(root.path, 'pubspec.yaml')).existsSync()) {
    throw const ObfuscateException('未找到 pubspec.yaml，请在 Flutter 项目中运行');
  }
  return root.path;
}

/// 一次混淆用到的路径，均为绝对路径。
class _ObfuscatePaths {
  const _ObfuscatePaths._(this.root, this.sourceDir, this.configFile,
      {required this.isCustom, required this.skipGenerated});

  /// 解析并检查路径；此时不会创建任何文件或目录。
  static _ObfuscatePaths resolve({String? sourceDir, String? configFile}) {
    _rejectBlank('--source-dir', sourceDir);
    _rejectBlank('--config-file', configFile);
    final root = _projectRoot();

    final source = resolveObfuscatePath(root, sourceDir ?? defaultSourceDir);
    _requireDirectory(sourceDir == null ? 'lib 目录' : '源码目录', source);

    final config = configFile == null
        ? p.join(source, appConfigName)
        : resolveObfuscatePath(root, configFile);
    if (configFile != null) _checkConfigFile(configFile, config);

    return _ObfuscatePaths._(root, source, config,
        isCustom: sourceDir != null || configFile != null, skipGenerated: sourceDir != null);
  }

  final String root;
  final String sourceDir;
  final String configFile;

  /// 是否指定了源码目录或配置文件。
  final bool isCustom;

  /// 是否跳过构建产物和第三方代码。自定义的源码目录可能包含整个工程（如 packages/）。
  final bool skipGenerated;

  /// 提示信息中的配置文件名称。
  String get configLabel => isCustom ? configFile : appConfigName;

  String get runConfigHint =>
      isCustom ? '请先用相同的路径参数运行 cli obfuscate config' : '请先运行 cli obfuscate config';
}

/// 把命令行传入的 [path] 转为绝对路径，相对路径以 [base] 为准。
///
/// `\` 在 macOS / Linux 上也当作分隔符，同一条命令可以在各平台使用。
String resolveObfuscatePath(String base, String path, {p.Context? context}) {
  final ctx = context ?? p.context;
  final unified = ctx.style == p.Style.windows ? path : path.replaceAll(r'\', '/');
  return ctx.normalize(ctx.join(base, unified));
}

void _rejectBlank(String option, String? value) {
  if (value != null && value.trim().isEmpty) throw FormatException('$option 不能为空');
}

void _requireDirectory(String label, String path, {String hint = ''}) {
  switch (FileSystemEntity.typeSync(path)) {
    case FileSystemEntityType.directory:
      return;
    case FileSystemEntityType.notFound:
      throw ObfuscateException('$label不存在: $path$hint');
    default:
      throw ObfuscateException('$label应为目录，实际是文件: $path');
  }
}

/// [input] 为用户传入的写法，[path] 为解析后的路径。文件和上级目录可以不存在。
void _checkConfigFile(String input, String path) {
  if (input.endsWith('/') || input.endsWith(r'\') || FileSystemEntity.isDirectorySync(path)) {
    throw ObfuscateException('--config-file 应为文件，实际是目录: $path，'
        '请写上文件名，如 ${p.join(path, appConfigName)}');
  }
  var parent = p.dirname(path);
  while (FileSystemEntity.typeSync(parent) == FileSystemEntityType.notFound &&
      p.dirname(parent) != parent) {
    parent = p.dirname(parent);
  }
  if (FileSystemEntity.isFileSync(parent)) {
    throw ObfuscateException('无法创建配置文件 $path：$parent 是文件，不是目录');
  }
}

/// 检查接口目录，返回判断文件是否属于接口目录的函数。
bool Function(File file) _apiFileTest(_ObfuscatePaths paths, String apiDir) {
  final source = paths.sourceDir;
  final apiPath = resolveObfuscatePath(source, apiDir);
  final fromRoot = resolveObfuscatePath(paths.root, apiDir);
  final isFromRoot = p.isWithin(source, fromRoot) && Directory(fromRoot).existsSync();
  _requireDirectory('接口目录', apiPath,
      hint: isFromRoot
          ? '\n--api-dir 相对源码目录，请改为 --api-dir ${p.relative(fromRoot, from: source)}'
          : '');

  // 绝对路径可能经过软链接（如 macOS 的 /tmp），按真实路径比较
  final realSource = Directory(source).resolveSymbolicLinksSync();
  final realApi = Directory(apiPath).resolveSymbolicLinksSync();
  if (!p.equals(realSource, realApi) && !p.isWithin(realSource, realApi)) {
    logWarning('⚠️ 接口目录不在源码目录 $source 内，不会收集其中的接口路径: $apiPath');
  }
  return (file) =>
      file.path.endsWith('.dart') &&
      p.isWithin(realApi, p.join(realSource, p.relative(file.path, from: source)));
}

String _defaultGroup(String root) {
  final yaml = loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync());
  final name = yaml is Map ? yaml['name']?.toString() ?? '' : '';
  return name.isEmpty ? '' : name[0].toUpperCase() + name.substring(1);
}

List<File> _scriptFiles(_ObfuscatePaths paths) {
  final files = <File>[];
  void walk(Directory dir) {
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is Directory) {
        if (!paths.skipGenerated || !_isGeneratedDir(entity)) walk(entity);
      } else if (entity is File &&
          _scriptExtensions.contains(p.extension(entity.path).toLowerCase())) {
        files.add(entity);
      }
    }
  }

  walk(Directory(paths.sourceDir));
  return files..sort((a, b) => a.path.compareTo(b.path));
}

/// 隐藏目录、第三方依赖，以及 Dart / Gradle 工程的 build 目录；源码中名为 build 的目录不算。
bool _isGeneratedDir(Directory dir) {
  final name = p.basename(dir.path);
  if (name.startsWith('.') || name == 'Pods' || name == 'node_modules') return true;
  return name == 'build' &&
      const ['pubspec.yaml', 'build.gradle', 'build.gradle.kts']
          .any((f) => File(p.join(dir.parent.path, f)).existsSync());
}

/// 写入全部文件；失败时还原已写的文件并抛出 [ObfuscateException]。
void _writeAll(Map<File, String> contents) {
  final originals = <File, List<int>?>{};
  try {
    contents.forEach((file, content) {
      final old = file.existsSync() ? file.readAsBytesSync() : null;
      file.parent.createSync(recursive: true);
      originals[file] = old;
      file.writeAsStringSync(content);
    });
  } on FileSystemException catch (e) {
    final failed = <String>[];
    originals.forEach((file, old) {
      try {
        if (old == null) {
          if (file.existsSync()) file.deleteSync();
        } else if (!_sameBytes(file.readAsBytesSync(), old)) {
          file.writeAsBytesSync(old);
        }
      } on FileSystemException {
        failed.add(file.path);
      }
    });
    throw ObfuscateException([
      '写入失败，${failed.isEmpty ? '未修改任何文件' : '且以下文件未能还原'}: '
          '${e.path} → ${e.osError?.message ?? e.message}',
      for (final path in failed) '  - $path',
    ].join('\n'));
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Map<String, dynamic>? _readConfig(_ObfuscatePaths paths) {
  final file = File(paths.configFile);
  if (!file.existsSync()) return null;
  final content = file.readAsStringSync();
  if (content.trim().isEmpty) return null;
  try {
    return jsonDecode(content) as Map<String, dynamic>;
  } on Object catch (e) {
    throw ObfuscateException('${paths.configLabel} 格式错误，未修改任何文件: $e');
  }
}

Map<String, String> _mapping(Map<String, dynamic> config, String key, String label) {
  final value = config[key];
  if (value == null) return {};
  if (value is! Map) throw ObfuscateException('$label 中的 $key 必须是对象');
  return value.map((k, v) => MapEntry(k.toString(), v.toString()));
}
