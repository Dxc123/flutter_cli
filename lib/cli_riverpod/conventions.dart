/// 读取 Riverpod 项目中生成代码要用到的部分：import 写法、错误类型、请求入口、会话、状态组件和国际化。
///
/// 各项目的文件位置和参数略有不同，因此按声明查找，不假定与模板完全一致。
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../cli_codegen/feature_support.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/generate_locales.dart';
import '../cli_codegen/source_editor.dart';
import '../utils/cli_project_files.dart';
import 'request_models.dart';

/// 当前登录会话：`authSessionProvider = AsyncNotifierProvider<[notifier], [session]?>`。
typedef SessionProvider = ({String path, String notifier, String session});

class RiverpodConventions {
  RiverpodConventions(this.project);

  final FlutterProject project;

  /// 提供 ConsumerWidget、Provider 等的包。
  String get riverpodImport =>
      project.hasDependency('hooks_riverpod') && !project.hasDependency('flutter_riverpod')
          ? 'package:hooks_riverpod/hooks_riverpod.dart'
          : 'package:flutter_riverpod/flutter_riverpod.dart';

  /// 生成的 Notifier 使用 2.x 的写法；3.x 移除了 AutoDisposeNotifier 和 valueOrNull，无法编译。
  void requireRiverpod2() {
    final version = _riverpodVersion();
    final major = int.tryParse(RegExp(r'\d+').stringMatch(version ?? '') ?? '');
    if (major == null || major < 3) return;
    throw CliException('项目使用 Riverpod $version，而规范和生成的代码基于 2.x（3.x 移除了 AutoDisposeNotifier、'
        'valueOrNull 等写法）。仍可使用 create page --no-provider、widget、api、datasource、repository '
        '和 generate 命令');
  }

  String? _riverpodVersion() {
    Object? parse(String path) {
      try {
        return loadYaml(project.read(path) ?? '');
      } on YamlException {
        return null;
      }
    }

    for (final package in ['flutter_riverpod', 'hooks_riverpod']) {
      if (parse('pubspec.lock') case {'packages': final Map packages}) {
        if (packages[package] case {'version': final String version}) return version;
      }
      if (parse('pubspec.yaml') case {'dependencies': final Map dependencies}) {
        if (dependencies[package] case final String constraint) return constraint;
      }
    }
    return null;
  }

  // ---- import ----

  /// analysis_options.yaml 中启用的 import 规则；都没启用时为 null。
  late final String? _importLint = () {
    final options = project.read('analysis_options.yaml') ?? '';
    for (final rule in ['always_use_package_imports', 'prefer_relative_imports']) {
      if (RegExp('^\\s*(?:-\\s*$rule|$rule\\s*:\\s*true)\\b', multiLine: true).hasMatch(options)) {
        return rule;
      }
    }
    return null;
  }();

  /// [from] 导入 [to] 时的写法：跨层用 `package:`，同一模块内用相对路径；项目启用了
  /// import 相关的 lint 时以它为准。
  String importUri(String from, String to) {
    final relative = switch (_importLint) {
      _ when !to.startsWith('lib/') => true, // 测试目录中的文件
      _ when !from.startsWith('lib/') => false,
      'always_use_package_imports' => false,
      'prefer_relative_imports' => true,
      _ => _unitOf(from) == _unitOf(to),
    };
    return relative ? p.posix.relative(to, from: p.posix.dirname(from)) : project.packageUri(to);
  }

  /// 文件所属的模块（`lib/features/<模块>`）或层（`lib/core`）。
  static String _unitOf(String path) =>
      p.posix.split(path).take(path.startsWith('lib/features/') ? 3 : 2).join('/');

  /// 新文件 [from] 的 import 部分：[packages] 为三方包，[files] 为项目内的文件。
  String imports(String from, {List<String> packages = const [], Iterable<String> files = const []}) {
    final uris = {for (final file in files) importUri(from, file)}.toList()..sort();
    String lines(Iterable<String> uris) => [for (final uri in uris) "import '$uri';"].join('\n');
    return [
      lines([...packages]..sort()),
      // 项目内的 import：先 package，后相对路径
      lines([
        ...uris.where((uri) => uri.startsWith('package:')),
        ...uris.where((uri) => !uri.startsWith('package:')),
      ]),
    ].where((block) => block.isNotEmpty).join('\n\n');
  }

  /// 在 [from] 的源码中导入 `lib/` 下的 [file]，已导入时原样返回。
  String addFileImport(String source, {required String from, required String file}) =>
      importFile(project, source, from: from, path: file, uri: importUri(from, file));

  /// 在 [from] 的源码中导入 core/models 里的 [names]（类或解析函数），避免多余的 import：已经能用到的不导入；
  /// 逐个导入模型、没有用 index.dart 的文件也逐个导入。
  String addModelImports(String source, {required String from, required Iterable<String> names}) {
    final models = p.posix.dirname(modelsIndexPath);
    final imported = {
      for (final d in parseDirectives(source))
        if (d.keyword == 'import')
          if (d.uri.startsWith('package:${project.packageName}/'))
            d.uri.replaceFirst('package:${project.packageName}', 'lib')
          else if (!d.uri.contains(':'))
            p.posix.normalize(p.posix.join(p.posix.dirname(from), d.uri)),
    };
    final separately = !imported.contains(modelsIndexPath) &&
        imported.any((path) => p.posix.isWithin(models, path));
    var result = source;
    for (final name in names) {
      final function =
          name.startsWith(RegExp('[A-Z]')) ? null : RegExp('\\b$name(?:<\\w+>)?\\s*\\(');
      if (visibleDeclaration(project, from, name, declaration: function) != null) continue;
      var file = modelsIndexPath;
      if (separately) {
        // 找不到的是这次新增的入参模型
        final path = visibleDeclaration(project, modelsIndexPath, name,
                keyword: 'export', declaration: function) ??
            requestModelsPath;
        final isPart = RegExp(r'^\s*part\s+of\b', multiLine: true)
            .hasMatch(maskSource(project.read(path) ?? ''));
        if (!isPart) file = path;
      }
      result = addFileImport(result, from: from, file: file);
    }
    return result;
  }

  // ---- 按声明查找 ----

  /// [dir] 下第一个匹配 [declaration]（在去掉注释和字符串的源码中）的 Dart 文件。
  String? findDeclaration(String dir, RegExp declaration) {
    final directory = Directory(project.file(dir).path);
    if (!directory.existsSync()) return null;
    final paths = [
      for (final file in collectProjectFiles(directory, (path) => path.endsWith('.dart'),
          dartSource: true))
        p.posix.joinAll(p.split(p.relative(file.path, from: project.root.path))),
    ]..sort();
    for (final path in paths) {
      if (declaration.hasMatch(maskSource(project.read(path)!))) return path;
    }
    return null;
  }

  String? _findClass(String dir, String name) =>
      findDeclaration(dir, RegExp('\\bclass\\s+$name\\b'));

  /// 顶层 Provider [name] 所在的文件。
  String? findProvider(String dir, String name) =>
      findDeclaration(dir, RegExp('^final\\s[^=;]*\\b$name\\s*=', multiLine: true));

  /// [dir] 中提供 [type] 的 Provider；变量名不限（如 orderDataSourceProvider），优先用 [name]。
  ({String name, String path})? findProviderOf(String dir, String type, {required String name}) {
    if (findProvider(dir, name) case final path?) return (name: name, path: path);
    final declaration = RegExp(
        '^final\\s+([a-z]\\w*)\\s*=\\s*Provider(?:\\s*\\.\\s*autoDispose)?\\s*<\\s*$type\\s*>\\s*\\(',
        multiLine: true);
    final path = findDeclaration(dir, declaration);
    return path == null
        ? null
        : (name: declaration.firstMatch(maskSource(project.read(path)!))![1]!, path: path);
  }

  // ---- core ----

  /// AppError 所在的文件。
  late final String errorPath = _findClass('lib/core', 'AppError') ??
      (throw const CliException('lib/core/error/ 中没有 AppError，生成的代码用它表示加载失败。'
          '请先添加该类，或用 cli init -t riverpod 补齐目录结构'));

  /// AppErrorKind 中第一个可用的取值，[candidates] 按优先顺序排列；都没有时返回 null。
  String? errorKind(List<String> candidates) {
    final values = RegExp(r'\benum\s+AppErrorKind\b[^{;]*\{([^};]*)')
        .firstMatch(maskSource(project.read(errorPath)!))?[1];
    if (values == null) return null;
    // 取值可能带构造参数：network('n')
    final names = {
      for (final value in splitTopLevel(values)) RegExp(r'^\w+').stringMatch(value),
    };
    return candidates.where(names.contains).firstOrNull;
  }

  /// ApiClient 所在的文件；没有规范要求的 `request<T>(path, {data, parser})` 时抛出 [CliException]。
  late final String apiClientPath = () {
    final path = _findClass('lib/core', 'ApiClient');
    final request = path == null
        ? ''
        : memberDeclaration(project.read(path)!, 'ApiClient', 'request') ?? '';
    // 返回 ApiResponse<T> 这样的信封，业务数据在它的 data 中
    if (RegExp(r'^Future<\w+<\w+>> request<\w+>\(').hasMatch(request) &&
        ['data', 'parser'].every(request.contains)) {
      return path!;
    }
    throw const CliException('lib/core/network/ 中需要有 '
        'Future<ApiResponse<T>> ApiClient.request<T>(path, {data, parser})，'
        '由它统一解析响应。可参考 cli create project:<名称> -t riverpod 生成的项目');
  }();

  /// apiClientProvider 所在的文件。
  late final String apiClientProviderPath = findProvider('lib/core', 'apiClientProvider') ??
      (throw const CliException('lib/core/network/ 中没有 apiClientProvider，数据源需要用它创建'));

  /// 会话 Provider；没有或写法不同时返回 null，生成的代码不检查登录状态。
  late final SessionProvider? session = () {
    final declaration = RegExp(
        r'\bauthSessionProvider\s*=\s*AsyncNotifierProvider\s*<\s*(\w+)\s*,\s*(\w+)\s*\?\s*>');
    final path = findDeclaration('lib/features', declaration);
    if (path == null || errorKind(const ['unauthorized']) == null) return null;
    final match = declaration.firstMatch(maskSource(project.read(path)!))!;
    return (path: path, notifier: match[1]!, session: match[2]!);
  }();

  /// 可直接使用的状态组件（类名 → 所在文件）：[name] 的必填参数都在 [arguments] 中，且
  /// [arguments] 都能传入。没有时返回 null。
  String? viewPath(String name, [Set<String> arguments = const {}]) {
    final path = _findClass('lib/core/widgets', name);
    final parameters = path == null ? null : constructorParameters(project.read(path)!, name);
    if (parameters == null || !arguments.every(parameters.containsKey)) return null;
    // 页面传入的错误是 Object
    if (arguments.contains('error') &&
        !RegExp(r'\b(?:Object\??|dynamic) error$')
            .hasMatch(memberDeclaration(project.read(path!)!, name, 'error') ?? '')) {
      return null;
    }
    final required = parameters.keys.where((name) => parameters[name]!);
    return required.every(arguments.contains) ? path : null;
  }

  /// `AppDialogs.toast(message)` 所在的文件，没有时返回 null。
  late final String? toastPath = () {
    final path = _findClass('lib/core/dialogs', 'AppDialogs');
    final toast =
        path == null ? null : memberDeclaration(project.read(path)!, 'AppDialogs', 'toast');
    return toast != null && RegExp(r'^static .*\(String \w+[,)]').hasMatch(toast) ? path : null;
  }();

  /// core/models/index.dart 中能从 JSON 解析的第一个业务模型，如 [Order, OrderInfo] 中的 Order。
  String? model(Iterable<String> candidates) => candidates
      .where((name) =>
          modelsExport(name) != null &&
          modelsExport(
                  name,
                  // 只有一个必填参数，并且不是 JSON 字符串
                  '$name\\.fromJson\\s*\\(\\s*(?!String\\b)\\w+(?:<[^()]*>)?\\??\\s+\\w+\\s*'
                  r'(?:,\s*)?(?:[\[{](?![^)]*\brequired\b)[^)]*)?\)') !=
              null)
      .firstOrNull;

  /// core/models/index.dart 导出的 [name] 所在的文件；默认查找类等类型，查找函数时用 [declaration]
  /// 指定写法（正则）。
  String? modelsExport(String name, [String? declaration]) =>
      visibleDeclaration(project, modelsIndexPath, name,
          keyword: 'export', declaration: declaration == null ? null : RegExp('\\b$declaration'));

  /// core/models 中有必填参数为 [parameters] 个的解析函数，如 `List<T> parseList<T>(raw, fromJson)`。
  bool hasParser(String name, int parameters) {
    final declaration = RegExp('\\b$name(?:<\\w+>)?\\s*\\(');
    final path = modelsExport(name, declaration.pattern.substring(2));
    if (path == null) return false;
    final source = maskSource(project.read(path)!);
    final open = declaration.firstMatch(source)!.end - 1;
    final list = splitTopLevel(source.substring(open + 1, matchBracket(source, open)));
    return list.where((p) => !p.startsWith(RegExp(r'[\[{]'))).length == parameters &&
        !list.any((p) => p.startsWith('{') && RegExp(r'\brequired\b').hasMatch(p));
  }

  // ---- 测试 ----

  /// 单元测试可以把 Dio 换成返回协议 JSON 的 FixtureAdapter 时，dioProvider 所在的文件和表示成功的
  /// code；ApiClient 还依赖其他对象，或响应信封不是 code / data 时返回 null。
  late final ({String dioPath, String successCode})? fixture = () {
    final dioPath = findProvider('lib/core', 'dioProvider');
    final envelopePath = _findClass('lib/core', 'ApiResponse');
    if (dioPath == null || envelopePath == null || !project.hasDependency('dio')) return null;
    final client = RegExp(r'\bApiClient\(\s*ref\s*\.\s*watch\(\s*dioProvider\s*\)\s*,?\s*\)');
    if (!client.hasMatch(maskSource(project.read(apiClientProviderPath)!))) return null;
    final envelope = project.read(envelopePath)!;
    final code = RegExp(r'\bisSuccess\s*=>\s*code\s*==\s*(\d+)\s*;').firstMatch(envelope)?[1];
    final keys = ['code', 'data'].every((k) => RegExp('''\\[['"]$k['"]\\]''').hasMatch(envelope));
    return code == null || !keys ? null : (dioPath: dioPath, successCode: code);
  }();

  // ---- 国际化 ----

  /// gen-l10n 配置；项目没有使用 ARB 时为 null。
  late final ArbConfig? l10n = () {
    if (!project.exists('l10n.yaml')) return null;
    final config = arbConfig(project);
    final usable = project.exists(p.posix.join(config.dir, config.template)) &&
        (config.output?.startsWith('lib/') ?? false);
    return usable ? config : null;
  }();

  /// 需要添加文案的 ARB（路径 → 内容）：模板、每种语言不带地区的文件，以及与模板保持全量一致的地区
  /// 文件；只覆盖部分文案的地区文件会回退到它的语言，不添加。空文件还不是有效的 ARB，不处理。
  Map<String, Map<String, dynamic>> arbs(ArbConfig config) {
    Map<String, dynamic>? read(String name) => readArb(project, p.posix.join(config.dir, name));
    final names = [
      for (final file in Directory(project.file(config.dir).path).listSync().whereType<File>())
        p.basename(file.path),
    ]..sort();
    final prefix = RegExp.escape(config.prefix);
    final locale = RegExp('^$prefix[a-z]{2,3}(_\\w+)?\\.arb\$');
    final keys = (read(config.template) ?? const {}).keys.where((key) => !key.startsWith('@'));
    return {
      for (final name in names)
        if (name == config.template || locale.hasMatch(name))
          if (read(name) case final arb?)
            if (locale.firstMatch(name)?[1] == null || keys.every(arb.containsKey))
              p.posix.join(config.dir, name): arb,
    };
  }
}
