import 'dart:io';

import 'package:path/path.dart' as p;

import '../scaffold_templates.g.dart';
import '../utils/cli_confirm.dart';
import '../utils/cli_log_until.dart';
import '../utils/cli_project_files.dart';
import 'bloc_project.dart';
import 'change_set.dart';
import 'command_args.dart';
import 'library_names.dart';
import 'source_editor.dart';

/// `cli create <kind>:<名称>` 在 Bloc 项目中支持的 kind（view 是 widget 的别名）。
const blocCreateKinds = ['page', 'cubit', 'bloc', 'widget', 'view', 'repository', 'api'];

const _diPath = 'lib/app/di.dart';
const _routesPath = 'lib/app/router/routes.dart';
const _routerPath = 'lib/app/router/app_router.dart';
const _apiClientPath = 'lib/api/api_client.dart';
const _apiExceptionPath = 'lib/api/api_exception.dart';
const _apiPathsPath = 'lib/api/api_paths.dart';
const _modelsPath = 'lib/models/models.dart';
const _contextExtensionsPath = 'lib/core/utils/extensions/context_extensions.dart';
const _loadingViewPath = 'lib/core/widgets/loading_view.dart';
const _errorViewPath = 'lib/core/widgets/error_view.dart';

const _jsonMap = 'Map<String, dynamic>';

/// 在 Bloc 项目中生成 [CommandArgs.kind] 对应的代码；[bloc] 为 true 时页面用 Bloc 代替 Cubit。
///
/// 成功或用户取消覆盖时返回 true。参数有误抛出 [FormatException]，项目不满足条件抛出
/// [BlocCliException]，两种情况都不会写入文件。
bool runBlocCreate(
  BlocProject project,
  CommandArgs args, {
  bool bloc = false,
  Confirm confirm = askUser,
}) {
  final kind = args.kind;
  if (!blocCreateKinds.contains(kind)) {
    throw FormatException('不支持的类型: "$kind"，可选: ${blocCreateKinds.join(' | ')}');
  }
  args.rejectExtra();
  if (args.withFile != null || args.from != null) {
    throw FormatException('create $kind 不支持 with / from');
  }
  if (bloc && kind != 'page' && kind != 'bloc') {
    throw FormatException('create $kind 不支持 --bloc，它只用于 page');
  }

  final changes = ChangeSet(project);
  String? hint;
  switch (kind) {
    case 'page':
      final name = args.requireName('页面名');
      final feature = _Feature(args.on ?? name, name, isBloc: bloc);
      _rejectLibraryNames(name, [feature.pageClass, ...feature.stateNames]);
      _createPage(changes, feature);
    case 'cubit' || 'bloc':
      final name = args.requireName('名称');
      final feature = _Feature(args.on ?? name, name, isBloc: kind == 'bloc');
      _rejectLibraryNames(name, feature.stateNames);
      _createStateManagement(changes, feature);
      hint = '页面级 $kind 在 GoRoute 的 builder 中提供，如:\n'
          '${feature.provider(_locatorIn(project.read(_diPath)) ?? 'getIt')}';
    case 'widget' || 'view':
      final name = args.requireName('组件名');
      _rejectLibraryNames(name, [pascalCase(name)]);
      _createWidget(changes, args.on, name);
    case 'repository':
      final name = args.requireName('仓库名');
      _createRepository(changes, args.on ?? name, name);
    case 'api':
      if (args.on != null) throw const FormatException('create api 不支持 on，接口统一放在 lib/api/');
      _createApi(changes, args.requireName('接口模块名'));
  }

  if (changes.contents.isEmpty && changes.manualSteps.isEmpty) {
    logInfo('已是最新，没有需要改动的内容');
  }
  if (changes.apply(confirm: confirm) && hint != null) logInfo(hint);
  return true;
}

/// 生成的类与 Flutter、常用依赖或 Dart SDK 中的类重名时，页面和路由表无法编译。
void _rejectLibraryNames(String name, List<String> classNames) {
  for (final className in classNames) {
    if (libraryNames.contains(className)) {
      throw FormatException('"$name" 对应的 $className 与 Flutter、常用依赖或 Dart SDK 中的类重名，请换一个名称，'
          '如 ${name}_info');
    }
  }
}

/// 一组 Cubit / Bloc（及其页面）用到的名称和路径。
class _Feature {
  _Feature(this.module, this.name, {required this.isBloc});

  final String module;
  final String name;
  final bool isBloc;

  String get flavour => isBloc ? 'bloc' : 'cubit';
  String get stateClass => '${pascalCase(name)}${isBloc ? 'Bloc' : 'Cubit'}';
  String get pageClass => '${pascalCase(name)}Page';
  List<String> get stateNames => ['${pascalCase(name)}State', '${pascalCase(name)}Status'];

  String get _presentation => 'features/$module/presentation';
  String get stateDir => 'lib/$_presentation/$flavour';

  /// Cubit / Bloc 所在的文件，state 和 event 是它的 part。
  String get statePath => '$stateDir/${name}_$flavour.dart';
  String get pagePath => 'lib/$_presentation/pages/${name}_page.dart';
  String get testPath => 'test/$_presentation/$flavour/${name}_${flavour}_test.dart';

  /// 触发首次加载的调用。
  String get start => isBloc ? 'add(const ${pascalCase(name)}Started())' : 'load()';

  /// 提供本 Cubit / Bloc 的 BlocProvider 代码。
  String provider(String locator) => 'BlocProvider(\n'
      '  create: (_) => $stateClass($locator())..$start,\n'
      '  child: const $pageClass(),\n'
      ')';

  /// 与模块同名的页面为 /order，其余为 /order/detail（去掉与模块重复的前缀）。
  String get routePath {
    final root = '/${_kebab(module)}';
    if (name == module) return root;
    final rest = name.startsWith('${module}_') ? name.substring(module.length + 1) : name;
    return '$root/${_kebab(rest)}';
  }

  Map<String, String> get values => {
        'module': module,
        'Module': pascalCase(module),
        'name': name,
        'Name': pascalCase(name),
        'flavour': flavour,
        'StateClass': stateClass,
        'start': start,
      };
}

String _kebab(String snake) => snake.replaceAll('_', '-');

String _render(BlocProject project, String template, Map<String, String> values) {
  var content = scaffoldTemplates['bloc']!['$template.template']!;
  for (final MapEntry(:key, :value) in {'package': project.packageName, ...values}.entries) {
    content = content.replaceAll('{{$key}}', value);
  }
  return content;
}

void _createPage(ChangeSet changes, _Feature feature) {
  final project = changes.project;
  // 路由表要导入生成的文件，其中的名称不能与它已导入的重复
  for (final name in [feature.stateClass, feature.pageClass, ...feature.stateNames]) {
    final other = _visibleDeclaration(project, _routerPath, name, except: {
      feature.statePath,
      '${feature.stateDir}/${feature.name}_state.dart',
      feature.pagePath,
    });
    if (other != null) {
      throw BlocCliException('$other 中已有同名的 $name 并在 $_routerPath 中使用，请换一个页面名'
          '${feature.name.startsWith(feature.module) ? '' : '，如 ${feature.module}_${feature.name}'}');
    }
  }
  if (_canReuseState(project, feature)) {
    logInfo('沿用已有的 ${feature.stateClass}（${feature.statePath}）');
  } else {
    _createStateManagement(changes, feature);
  }

  final exception = project.read(_apiExceptionPath)!;
  final localized = RegExp(r'\blocalizedMessage\s*\(').hasMatch(maskSource(exception)) &&
      project.exists(_contextExtensionsPath);
  final message = localized
      ? 'state.error?.localizedMessage(context.l10n) ?? context.l10n.errorUnknown'
      : "state.error?.message ?? ''";

  final read = 'context.read<${feature.stateClass}>()';
  final retry = feature.isBloc ? '() => $read.${feature.start}' : '$read.load';

  final hasLoadingView = classBody(project.read(_loadingViewPath) ?? '', 'LoadingView') != null;
  final errorViewSource = project.read(_errorViewPath) ?? '';
  final hasErrorView = classHasMember(errorViewSource, 'ErrorView', 'message') &&
      classHasMember(errorViewSource, 'ErrorView', 'onRetry');

  final imports = [
    // 扩展方法需要导入声明它的文件；写成类的方法时不需要
    if (localized && !classHasMember(exception, 'ApiException', 'localizedMessage'))
      project.packageUri(_apiExceptionPath),
    if (localized) project.packageUri(_contextExtensionsPath),
    if (hasErrorView) project.packageUri(_errorViewPath),
    if (hasLoadingView) project.packageUri(_loadingViewPath),
    '../${feature.flavour}/${feature.name}_${feature.flavour}.dart',
  ];

  changes.create(
    feature.pagePath,
    _render(project, 'page', {
      ...feature.values,
      'imports': [for (final uri in imports) "import '$uri';"].join('\n'),
      'loadingView': hasLoadingView
          ? 'const LoadingView()'
          : 'const Center(child: CircularProgressIndicator())',
      'errorView': hasErrorView
          ? '''
ErrorView(
              message: $message,
              onRetry: $retry,
            )'''
          : '''
Center(
              child: TextButton.icon(
                onPressed: $retry,
                icon: const Icon(Icons.refresh),
                label: Text($message),
              ),
            )''',
    }),
  );
  _addRoute(changes, feature);
}

/// 先用 `create cubit` 生成并修改过、之后才创建页面时，只要页面用到的部分还在就不重新生成。
bool _canReuseState(BlocProject project, _Feature feature) {
  final source = project.read(feature.statePath);
  if (source == null ||
      project.exists(feature.pagePath) ||
      classBody(project.read(_apiExceptionPath) ?? '', 'ApiException') == null) {
    return false;
  }
  final name = pascalCase(feature.name);
  final state = project.read('${feature.stateDir}/${feature.name}_state.dart') ?? '';
  final values = RegExp('\\benum\\s+${name}Status\\s*\\{([^};]*)').firstMatch(maskSource(state))?[1];
  final started = feature.isBloc
      ? RegExp('\\bconst\\s+${name}Started\\(\\s*\\)').hasMatch(
          maskSource(project.read('${feature.stateDir}/${feature.name}_event.dart') ?? ''))
      : RegExp(r' load\((?: ?[\[{](?!.*\brequired\b).*)?\)$')
          .hasMatch(memberDeclaration(source, feature.stateClass, 'load') ?? '');
  // 路由表用 get_it 中的一个依赖创建它
  final oneDependency = RegExp('\\b${feature.stateClass}\\(\\s*(?:\\w+\\s+)?(?:this\\s*\\.\\s*)?\\w+\\s*,?\\s*\\)');
  return started &&
      oneDependency.hasMatch(maskSource(source)) &&
      // 页面的 switch 要求正好是这些状态
      values != null &&
      (values.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty).toList()..sort())
              .join(',') ==
          'failure,initial,loading,success' &&
      classHasMember(state, '${name}State', 'status') &&
      (memberDeclaration(state, '${name}State', 'error')?.contains('ApiException?') ?? false);
}

/// 生成 Cubit / Bloc、state、event、测试，并在模块仓库中准备好它调用的加载方法。
void _createStateManagement(ChangeSet changes, _Feature feature) {
  final project = changes.project;
  if (classBody(project.read(_apiExceptionPath) ?? '', 'ApiException') == null) {
    throw const BlocCliException('$_apiExceptionPath 中没有 ApiException，生成的 Cubit / Bloc 用它表示加载失败。'
        '请先添加该类，或用 cli init 补齐目录结构');
  }
  final other = _Feature(feature.module, feature.name, isBloc: !feature.isBloc);
  if (project.exists(other.statePath)) {
    throw BlocCliException('${other.statePath} 已存在，再生成 ${feature.stateClass} 会出现重名的 '
        '${pascalCase(feature.name)}State。请换一个名称，或先删除已有的 ${other.stateClass}');
  }
  for (final package in ['flutter_bloc', 'equatable']) {
    if (!project.hasDependency(package)) {
      logWarning('pubspec.yaml 未依赖 $package，请执行 flutter pub add $package');
    }
  }

  void create(String path, String template) =>
      changes.create(path, _render(project, template, feature.values));

  create(feature.statePath, feature.flavour);
  if (feature.isBloc) create('${feature.stateDir}/${feature.name}_event.dart', 'event');
  create('${feature.stateDir}/${feature.name}_state.dart', 'state');
  _addLoadMethod(changes, feature.module, feature.name);
  if (project.hasDependency('bloc_test')) {
    final repository = '${pascalCase(feature.module)}Repository';
    final fakeable = {
      'ApiException': project.read(_apiExceptionPath)!,
      repository: changes.read(_repositoryPath(feature.module, feature.module)) ?? '',
    };
    // 测试用 implements 伪造这两个类
    final closed = [
      for (final MapEntry(key: type, value: source) in fakeable.entries)
        if (classModifiers(source, type).any(const {'final', 'sealed', 'base'}.contains)) type,
    ];
    if (closed.isEmpty) {
      create(feature.testPath, 'state_test');
    } else {
      logWarning('${closed.join('、')} 不允许在其他文件中 implements，未生成 ${feature.stateClass} 的测试');
    }
  }
}

/// 在模块仓库中添加 `load<Name>()`；仓库不存在时创建并注册。
void _addLoadMethod(ChangeSet changes, String module, String name) {
  final path = _repositoryPath(module, module);
  final type = '${pascalCase(module)}Repository';
  final method = 'load${pascalCase(name)}';
  final code = '  /// 加载 $name 的数据：在此调用 api 层\n  Future<void> $method() async {}';

  if (!changes.exists(path)) {
    final empty = _render(changes.project, 'repository', {'Name': pascalCase(module)});
    changes.create(path, appendToClass(empty, type, code)!);
    _register(changes, type: type, suffix: 'Repository', path: path, injected: false);
    return;
  }
  final existing = memberDeclaration(changes.read(path)!, type, method);
  // 生成的 Cubit / Bloc 和测试按这个签名调用、重写它
  if (existing != null && !existing.endsWith('Future<void> $method()')) {
    throw BlocCliException('$path 中已有 $existing，与要生成的 Future<void> $method() 不同。请换一个名称');
  }
  if (existing == null && _appendToRepository(changes, path, type, code)) {
    _addToImplementers(changes, type, {method: '  @override\n  Future<void> $method() async {}'});
  }
  _ensureRegistered(changes, type: type, path: path);
}

/// 在仓库类中添加方法；抽象类的方法写在实现类中，交给用户处理。返回是否已添加。
bool _appendToRepository(ChangeSet changes, String path, String type, String code) {
  final before = changes.read(path);
  changes.edit(
      path,
      (source) => _isAbstract(source, type)
          ? null
          : appendToClass(source, type, code, blankLine: true),
      manualStep: '在 class $type（抽象类时还包括它的实现类）中添加:\n$code');
  return changes.read(path) != before;
}

bool _isAbstract(String source, String type) =>
    classModifiers(source, type).any(const {'abstract', 'sealed', 'interface'}.contains);

String _repositoryPath(String module, String name) =>
    'lib/features/$module/repository/${name}_repository.dart';

/// 仓库新增方法后，`implements` 它的类也要补上，否则无法编译：[methods] 为方法名 → 重写的代码。
///
/// 测试中手写的 Fake 自动添加，lib 中的实现类提示手动添加。
void _addToImplementers(ChangeSet changes, String repository, Map<String, String> methods,
    {List<String> imports = const []}) {
  final project = changes.project;
  final declaration = RegExp(
      r'\bclass\s+(\w+)\b([^{;]*\bimplements\b[^{;]*\b' + repository + r'\b[^{;]*)\{');
  for (final path in _filesMentioning(changes, repository)) {
    final source = changes.read(path)!;
    for (final match in declaration.allMatches(maskSource(source))) {
      final name = match[1]!;
      // 继承 Fake / Mock 或自己实现了 noSuchMethod 的不需要逐个重写
      if (RegExp(r'\bextends\s+(?:\w+\s*\.\s*)?(?:Fake|Mock)\b').hasMatch(match[2]!) ||
          classHasMember(source, name, 'noSuchMethod')) {
        continue;
      }
      final code = [
        for (final MapEntry(key: method, value: code) in methods.entries)
          if (!classHasMember(source, name, method)) code,
      ].join('\n\n');
      if (code.isEmpty) continue;
      changes.edit(path, (source) {
        if (path.startsWith('lib/')) return null;
        final result = appendToClass(source, name, code, blankLine: true);
        return result == null
            ? null
            : imports.fold<String>(
                result, (s, uri) => _importFile(project, s, from: path, path: uri));
      }, manualStep: '在 class $name 中添加:\n$code');
    }
  }
}

/// lib 和测试目录中出现过 [name] 的 Dart 文件（不含 mockito 生成的），路径相对项目根目录。
List<String> _filesMentioning(ChangeSet changes, String name) {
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

/// 添加路由常量和 GoRoute；任何一处无法自动插入时两处都不改，改为提示手动添加。
void _addRoute(ChangeSet changes, _Feature feature) {
  final project = changes.project;
  final constant = camelCase(feature.name);
  if (dartKeywords.contains(constant)) {
    throw FormatException('页面名不能是 Dart 关键字: "${feature.name}"，请换一个名称，'
        '如 ${feature.name}_detail');
  }
  final routes = changes.read(_routesPath) ?? '';
  final router = changes.read(_routerPath) ?? '';
  final locator = _locatorIn(changes.read(_diPath));
  final provider = feature.provider(locator ?? 'getIt');

  if (classHasMember(routes, 'Routes', constant)) {
    if (!project.exists(feature.pagePath)) {
      throw BlocCliException('Routes.$constant 已被其他页面使用，请换一个页面名'
          '${feature.name.startsWith(feature.module) ? '' : '，如 ${feature.module}_${feature.name}'}');
    }
    // 重复执行时保留已有路由；只有路由表还没提供这个 Cubit / Bloc 时才提示
    changes.edit(_routerPath, (source) => source.contains(feature.stateClass) ? source : null,
        manualStep: '用 BlocProvider 提供 ${feature.stateClass}:\n$provider');
    return;
  }

  for (final MapEntry(key: other, value: pattern) in _routePatterns(routes).entries) {
    if (pattern == feature.routePath) {
      throw BlocCliException('路由 ${feature.routePath} 已被 Routes.$other 使用，请换一个页面名');
    }
    if (_routeMatches(pattern, feature.routePath)) {
      logWarning('⚠️ 已有的路由 Routes.$other（$pattern）会先匹配到 ${feature.routePath}，'
          '请把新增的 GoRoute 移到它前面');
    }
  }

  final constantCode = _stringConstant(routes, constant, feature.routePath);
  final route = 'GoRoute(\n'
      '  path: Routes.$constant,\n'
      '  builder: (context, state) => ${provider.replaceAll('\n', '\n  ')},\n'
      ')';
  final imports = [feature.statePath, feature.pagePath, _diPath, _routesPath];

  final newRoutes = appendToClass(routes, 'Routes', constantCode);
  // di.dart 中没有可用的 get_it 实例时，生成的 GoRoute 无法编译，同样交给用户处理
  final newRouter = locator == null ? null : appendGoRoute(router, route);
  final canEdit = newRoutes != null && newRouter != null;
  changes
    ..edit(_routesPath, (_) => canEdit ? newRoutes : null,
        manualStep: '在 class Routes 中添加:\n$constantCode')
    ..edit(_routerPath, (_) {
      if (!canEdit) return null;
      var source = addImport(newRouter, 'package:flutter_bloc/flutter_bloc.dart',
          packageName: project.packageName);
      for (final path in imports) {
        source = _importFile(project, source, from: _routerPath, path: path);
      }
      return source;
    },
        manualStep: '${[for (final path in imports) "import '${project.packageUri(path)}';"].join('\n')}\n'
            '在 GoRouter 的 routes 中添加:\n$route,');
}

/// class Routes 中的路由常量：常量名 → 路径。
Map<String, String> _routePatterns(String routes) {
  final masked = maskSource(routes);
  return {
    for (final m in RegExp(r'''\bstatic\s+const\s+(?:String\s+)?(\w+)\s*=\s*(['"])(.*?)\2''')
        .allMatches(routes))
      if (masked.startsWith('static', m.start)) m[1]!: m[3]!,
  };
}

/// 带参数的 [pattern]（如 /user/:id）是否会匹配 [path]。
bool _routeMatches(String pattern, String path) {
  final a = pattern.split('/'), b = path.split('/');
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!a[i].startsWith(':') && a[i] != b[i]) return false;
  }
  return true;
}

void _createWidget(ChangeSet changes, String? module, String name) {
  final dir =
      module == null ? 'lib/core/widgets' : 'lib/features/$module/presentation/widgets';
  changes.create('$dir/$name.dart',
      _render(changes.project, 'widget', {'Name': pascalCase(name)}));
}

/// 生成仓库；同名 api 有详情 / 列表接口时注入并转发。已有的仓库只追加缺少的方法，不覆盖。
void _createRepository(ChangeSet changes, String module, String name) {
  final project = changes.project;
  final path = _repositoryPath(module, name);
  final type = '${pascalCase(name)}Repository';
  final apiType = '${pascalCase(name)}Api';
  final apiPath = 'lib/api/${name}_api.dart';

  final isNew = !changes.exists(path);
  if (isNew) {
    changes.create(path, _render(project, 'repository', {'Name': pascalCase(name)}));
  }

  final methods = _forwardedMethods(project.read(apiPath) ?? '', pascalCase(name));
  final source = changes.read(path)!;
  final missing = methods.where((m) => !classHasMember(source, type, m.name)).toList();
  final needsModels = missing.any((m) => m.returnType != _jsonMap);
  var injected = false;
  changes.edit(path, (source) {
    if (missing.isEmpty) return source;
    final body = classBody(source, type);
    if (body == null || _isAbstract(source, type)) return null;

    final code = maskSource(source).substring(body.$1, body.$2);
    // `final OrderApi _api;` 或 `final _api = getIt<OrderApi>();`
    var field = (RegExp('\\b$apiType\\s+(\\w+)\\s*;').firstMatch(code) ??
        RegExp('\\b(\\w+)\\s*=\\s*[\\w.]+\\s*<\\s*$apiType\\s*>\\s*\\(').firstMatch(code))?[1];
    // 方法里的同名局部变量不算
    if (field != null && !classHasMember(source, type, field)) field = null;
    var result = source;
    if (field == null) {
      // 已有其他构造函数或同名字段时不猜测怎么注入
      if (RegExp('\\b(?:$type\\s*[(.]|$apiType\\b)').hasMatch(code) ||
          classHasMember(source, type, '_api')) {
        return null;
      }
      field = '_api';
      injected = true;
      result = result.replaceRange(body.$1 + 1, body.$1 + 1,
          '\n  $type(this._api);\n\n  final $apiType _api;\n');
    }
    for (final method in missing) {
      result = appendToClass(result, type, method.code(field), blankLine: true)!;
    }
    result = _importFile(project, result, from: path, path: apiPath);
    return needsModels ? _importFile(project, result, from: path, path: _modelsPath) : result;
  },
      manualStep: '注入 $apiType 后，在 class $type（抽象类时还包括它的实现类）中添加:\n'
          '${missing.map((m) => m.code('_api')).join('\n\n')}');
  if (!isNew && changes.read(path) != source) {
    _addToImplementers(
      changes,
      type,
      {
        for (final m in missing)
          m.name: '  @override\n  ${m.signature} async => throw UnimplementedError();',
      },
      imports: [if (needsModels) _modelsPath],
    );
  }

  if (!isNew && injected) {
    final usage = RegExp('\\b$type\\s*\\(\\s*\\)|\\bextends\\s+$type\\b');
    for (final other in _filesMentioning(changes, type)) {
      if (other == path || other == _diPath || !usage.hasMatch(maskSource(changes.read(other)!))) {
        continue;
      }
      changes.edit(other, (_) => null,
          manualStep: '$type 的构造函数新增了参数 $apiType，请在 $type() 或子类的构造函数中传入');
    }
  }
  if (isNew || injected) {
    _register(changes, type: type, suffix: 'Repository', path: path, injected: injected);
  } else {
    _ensureRegistered(changes, type: type, path: path);
  }
}

/// 仓库中转发 api 的方法。
typedef _Forward = ({
  String name,
  String returnType,
  String signature,
  String Function(String field) code,
});

/// [api] 源码中由 `create api` 生成的 `get<Name>Detail` / `get<Name>List` 对应的转发方法。
List<_Forward> _forwardedMethods(String api, String name) {
  final masked = maskSource(api);
  _Forward? forward(String suffix, String apiParameter, String parameter, String argument) {
    final returnType =
        RegExp('Future<(.+)>\\s+get$name$suffix\\(\\s*$apiParameter\\s+\\w+\\s*\\)')
            .firstMatch(masked)?[1];
    if (returnType == null) return null;
    final signature = 'Future<$returnType> fetch$name$suffix($parameter)';
    return (
      name: 'fetch$name$suffix',
      returnType: returnType,
      signature: signature,
      code: (field) {
        final call = '$field.get$name$suffix($argument);';
        final line = '  $signature => $call';
        return line.length <= 100 ? line : '  $signature =>\n      $call';
      },
    );
  }

  return [
    if (forward('Detail', 'String', 'String id', 'id') case final detail?) detail,
    if (forward('List', 'int', '{required int page}', 'page') case final list?) list,
  ];
}

void _createApi(ChangeSet changes, String name) {
  final project = changes.project;
  final client = maskSource(project.read(_apiClientPath) ?? '');
  final get = RegExp(r'\bget<\w+>\s*\(').firstMatch(client);
  final close = get == null ? null : matchBracket(client, get.end - 1);
  final parameters = close == null ? '' : client.substring(get!.end, close);
  if (!parameters.contains('parser') || !parameters.contains('queryParameters')) {
    throw const BlocCliException('$_apiClientPath 中需要有 ApiClient.get<T>(path, {parser, queryParameters})，'
        '由它统一解析响应。可参考 cli create project:<名称> -t bloc 生成的项目');
  }
  if (!_exportsModel(project, 'PageData')) {
    throw const BlocCliException('$_modelsPath 没有导出 PageData，列表接口需要用它解析分页数据');
  }

  final pascal = pascalCase(name);
  final field = camelCase(name);
  final hasModel = _exportsModel(project, pascal);
  String parse(String json) =>
      hasModel ? '$pascal.fromJson($json as $_jsonMap)' : '$json as $_jsonMap';

  final path = 'lib/api/${name}_api.dart';
  changes.create(
    path,
    _render(project, 'api', {
      'name': name,
      'Name': pascal,
      'field': field,
      'model': hasModel ? pascal : _jsonMap,
      'parseJson': parse('json'),
      'parseItem': parse('item'),
    }),
  );

  final apiPaths = changes.read(_apiPathsPath) ?? '';
  _checkApiPath(apiPaths, '${field}List', 'static const String ${field}List', RegExp(r'^[^(]*$'));
  _checkApiPath(apiPaths, '${field}Detail', 'static String ${field}Detail(String id)',
      RegExp(r'\((?:(?:String|Object)\??|dynamic)? ?\w+(?:, ?(?:\[.*\]|\{(?!.*\brequired\b).*\}))?,? ?\)$'));
  final constants = {
    '${field}List': '  /// $name 列表（分页），GET\n'
        '${_stringConstant(apiPaths, '${field}List', '/${_kebab(name)}/list')}',
    '${field}Detail': '  /// $name 详情，GET\n'
        "  static String ${field}Detail(String id) => '/${_kebab(name)}/\$id';",
  };
  changes.edit(_apiPathsPath, (source) {
    String? result = source;
    for (final MapEntry(key: member, value: code) in constants.entries) {
      if (result == null || classHasMember(result, 'ApiPaths', member)) continue;
      result = appendToClass(result, 'ApiPaths', code, blankLine: true);
    }
    return result;
  }, manualStep: '在 class ApiPaths 中添加:\n${constants.values.join('\n\n')}');

  _register(changes, type: '${pascal}Api', suffix: 'Api', path: path, injected: true);
}

/// 生成的接口类会使用 [member]；已有同名成员但写法不同（[expected] 之外）时无法编译。
void _checkApiPath(String apiPaths, String member, String expected, RegExp usable) {
  final existing = memberDeclaration(apiPaths, 'ApiPaths', member)
      ?.replaceAll(RegExp(r'@[\w.]+(?:\([^()]*\))? ?'), '');
  if (existing != null && !usable.hasMatch(existing)) {
    throw BlocCliException('$_apiPathsPath 中已有 $existing，与要生成的 $expected 不同。'
        '请先改名，或换一个接口模块名');
  }
}

/// models.dart 是否导出了可从 JSON 解析的类 [className]。
bool _exportsModel(BlocProject project, String className) {
  final path = _visibleDeclaration(project, _modelsPath, className, keyword: 'export');
  return path != null && project.read(path)!.contains('$className.fromJson(');
}

/// [from] 能用到的类型 [name]（不带前缀）在本项目哪个文件中声明，没有时返回 null。
///
/// [keyword] 为 import 时查找它导入的文件，为 export 时查找它导出的文件；包括这些文件再导出的文件和
/// part。[except] 中的文件不算。
String? _visibleDeclaration(BlocProject project, String from, String name,
    {String keyword = 'import', Set<String> except = const {}}) {
  final prefix = 'package:${project.packageName}/';
  final declaration = RegExp('\\b(?:class|enum|mixin|typedef|extension\\s+type)\\s+$name\\b');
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
      if (!except.contains(path) && declaration.hasMatch(maskSource(project.read(path) ?? ''))) {
        return path;
      }
      if (search(path, const {'export', 'part'}) case final found?) return found;
    }
    return null;
  }

  return search(from, {keyword});
}

/// 已有的仓库还没注册到 get_it 时补上：生成的路由表用 get_it 创建 Cubit / Bloc，否则运行时报错。
void _ensureRegistered(ChangeSet changes, {required String type, required String path}) {
  final source = changes.read(path)!;
  if (RegExp(r'@\s*(?:[iI]njectable|[lL]azySingleton|[sS]ingleton)\b').hasMatch(maskSource(source))) {
    return; // 由 injectable 注册
  }
  final others = [
    for (final other in _filesMentioning(changes, type))
      if (other.startsWith('lib/') && other != path) changes.read(other)!,
  ];
  if (others.any((other) => registersType(other, type))) return;

  final body = classBody(source, type);
  final parameters = body == null
      ? null
      : RegExp('\\b$type\\s*\\(([^()]*)\\)')
          .firstMatch(maskSource(source).substring(body.$1, body.$2))?[1];
  final canCreate = body != null && !_isAbstract(source, type) && (parameters ?? '').trim().isEmpty;
  // 可能用认不出的写法注册过，如 registerSingleton(repository)
  final isUnclear =
      others.any((other) => RegExp(r'\.\s*register[A-Z]\w*\s*\(').hasMatch(maskSource(other)));
  if (canCreate && !isUnclear) {
    _register(changes, type: type, suffix: 'Repository', path: path, injected: false);
    return;
  }
  final locator = _locatorIn(changes.read(_diPath)) ?? 'getIt';
  changes.edit(_diPath, (_) => null,
      manualStep: '如果 $type 还没有注册到 get_it，请添加:\n'
          "import '${changes.project.packageUri(path)}';\n"
          '$locator.registerLazySingleton<$type>(() => ${canCreate ? '$type()' : '/* 创建 $type */'});');
}

/// 在 di.dart 中注册 [type]；[injected] 表示构造函数需要传入 get_it 中的依赖。
void _register(
  ChangeSet changes, {
  required String type,
  required String suffix,
  required String path,
  required bool injected,
}) {
  final project = changes.project;
  // 另一个模块的同名类会被当成已注册
  final other = _visibleDeclaration(project, _diPath, type, except: {path});
  if (other != null) {
    throw BlocCliException('$other 中已有同名的 $type 并在 $_diPath 中使用，请换一个名称');
  }
  String factory(String locator) => '$type(${injected ? '$locator()' : ''})';
  final locator = _locatorIn(changes.read(_diPath)) ?? 'getIt';

  changes.edit(_diPath, (source) {
    final result = addRegistration(source, type: type, suffix: suffix, factory: factory);
    if (result == null) return null;
    if (result != source) return _importFile(project, result, from: _diPath, path: path);
    // 之前注册时构造函数还没有参数（如先生成页面，后来才注入 api）
    return injected ? injectRegistration(source, type: type, factory: factory) : source;
  },
      manualStep: "import '${project.packageUri(path)}';\n"
          '$locator.registerLazySingleton<$type>(() => ${factory(locator)});');
}

/// di.dart 中声明的顶层 get_it 实例名（getIt、sl 等），没有时返回 null。
String? _locatorIn(String? source) => source == null
    ? null
    : RegExp(r'^\w[\w ]*\s([A-Za-z]\w*)\s*=>?\s*GetIt\s*\.\s*(?:instance|I|asNewInstance)\b',
            multiLine: true)
        .firstMatch(maskSource(source))?[1];

/// 在 [from] 的源码中导入项目内的 [path]；已用相对路径导入时不重复添加。
String _importFile(BlocProject project, String source,
        {required String from, required String path}) =>
    addImport(source, project.packageUri(path),
        packageName: project.packageName,
        aliases: [p.posix.relative(path, from: p.posix.dirname(from))]);

/// 字符串常量声明，是否写类型与 [source] 中已有的常量一致。
String _stringConstant(String source, String name, String value) {
  final typed = RegExp(r'\bstatic\s+const\s+String\s').hasMatch(maskSource(source));
  return "  static const ${typed ? 'String ' : ''}$name = '$value';";
}
