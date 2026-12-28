/// 路由（规范第 10 节）：RouteNames 常量和 GoRoute。
library;

import 'dart:io';

import '../cli_codegen/change_set.dart';
import '../cli_codegen/feature_support.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/source_editor.dart';
import 'conventions.dart';
import 'data_layer.dart';

const routeNamesPath = 'lib/app/router/route_names.dart';
const routerPath = 'lib/app/router/app_router.dart';

/// app_router.dart 中的 GoRoute 达到这个数量后，新模块的路由写到单独的文件（规范：约 30 条时拆分）。
const _splitThreshold = 30;

/// 登录、启动流程所在的模块，其中的页面不要求已登录。
const publicModules = {'auth', 'startup'};

/// 一个页面的路由。
class PageRoute {
  const PageRoute({
    required this.module,
    required this.name,
    required this.pagePath,
    required this.pageClass,
    this.param,
  });

  final String module;
  final String name;
  final String pagePath;
  final String pageClass;

  /// 路径参数（小驼峰），如 orderId。
  final String? param;

  String get constant => camelCase(name);

  String get _suggestion => nameSuggestion(module, name);

  /// 如 /order/detail，有参数时为 /order/detail/:orderId。
  String get path => '${featureRoutePath(module, name)}${param == null ? '' : '/:$param'}';

  String get goRoute {
    final page = param == null
        ? 'const $pageClass()'
        : "$pageClass($param: state.pathParameters['$param']!)";
    return 'GoRoute(\n'
        '  name: RouteNames.$constant,\n'
        '  path: RouteNames.${constant}Path,\n'
        '  builder: (context, state) => $page,\n'
        ')';
  }
}

/// 添加 RouteNames 常量和 GoRoute；任何一处无法自动插入时都不改，改为提示手动添加。
///
/// 模块有 `<模块>_routes.dart` 时写在其中；项目按模块拆分路由时新建该文件，否则写在 app_router.dart。
void addRoute(ChangeSet changes, RiverpodConventions conventions, PageRoute route) {
  final project = changes.project;
  final PageRoute(:constant, :pagePath, :pageClass, :module) = route;
  if (dartKeywords.contains(constant)) {
    throw FormatException('页面名不能是 Dart 关键字: "${route.name}"，请换一个名称，如 ${route.name}_info');
  }
  final names = changes.read(routeNamesPath) ?? '';
  final router = changes.read(routerPath) ?? '';
  final moduleRoutesPath = 'lib/features/$module/${module}_routes.dart';
  final moduleRoutes = changes.read(moduleRoutesPath);

  final existing = ['', 'Path'].where((s) => classHasMember(names, 'RouteNames', '$constant$s'));
  if (existing.isNotEmpty) {
    if (!project.exists(pagePath) || existing.length == 1) {
      throw CliException('RouteNames.$constant${existing.first} 已被其他页面使用，请换一个页面名'
          '${route._suggestion}');
    }
    // 重复执行时保留已有路由，只有还没有 GoRoute，或重新生成的页面换了参数时才提示
    final path = moduleRoutes == null ? routerPath : moduleRoutesPath;
    final source = maskSource('$router\n${moduleRoutes ?? ''}');
    final use = RegExp('\\b$pageClass\\s*\\(').firstMatch(source);
    if (use == null) {
      changes.edit(path, (_) => null, manualStep: '在路由表中添加:\n${route.goRoute},');
      return;
    }
    final arguments = source.substring(use.end, matchBracket(source, use.end - 1) ?? use.end);
    final matches = route.param == null
        ? arguments.trim().isEmpty
        : RegExp('\\b${route.param}\\s*:').hasMatch(arguments);
    if (changes.contents.containsKey(pagePath) && !matches) {
      changes
        ..edit(routeNamesPath, (_) => null,
            manualStep: '页面的参数变了，请把 ${constant}Path 改为 ${dartString(route.path)}')
        ..edit(path, (_) => null, manualStep: '页面的参数变了，请把它的 GoRoute 改为:\n${route.goRoute},');
    }
    return;
  }

  _checkConflicts(changes, route, stringConstants(names, 'RouteNames'));
  final nameCode = '${stringConstant(names, constant, kebabCase(route.name))}\n'
      '${stringConstant(names, '${constant}Path', route.path)}';
  final newNames = appendToClass(names, 'RouteNames', nameCode, blankLine: true);

  // 路由表所在的文件 → 新内容；为空表示找不到插入位置
  final edits = <String, String>{};
  if (moduleRoutes != null) {
    final variable = _routesVariable(moduleRoutes);
    if (variable != null) {
      if (appendToListVariable(moduleRoutes, variable, route.goRoute) case final source?) {
        edits[moduleRoutesPath] =
            _import(conventions, source, moduleRoutesPath, [pagePath, routeNamesPath]);
      }
    }
  } else if (_splitsRoutes(project, router)) {
    final variable = '${camelCase(module)}Routes';
    if (appendGoRoute(router, '...$variable') case final source?) {
      edits[routerPath] = _import(conventions, source, routerPath, [moduleRoutesPath]);
      final file = renderRiverpod('routes', {
        'imports': conventions.imports(moduleRoutesPath,
            packages: ['package:go_router/go_router.dart'], files: [routeNamesPath, pagePath]),
        'module': module,
        'module_field': camelCase(module),
      });
      edits[moduleRoutesPath] = appendToListVariable(file, variable, route.goRoute)!;
    }
  } else if (appendGoRoute(router, route.goRoute) case final source?) {
    final other = visibleDeclaration(project, routerPath, pageClass, except: {pagePath});
    if (other != null) {
      throw CliException('$other 中已有同名的 $pageClass 并在 $routerPath 中使用，请换一个页面名'
          '${route._suggestion}');
    }
    edits[routerPath] = _import(conventions, source, routerPath, [pagePath, routeNamesPath]);
  }

  if (publicModules.contains(module) && RegExp(r'\bredirect\s*:').hasMatch(maskSource(router))) {
    changes.note('⚠️ 未登录时要能打开 $pageClass 的话，请在 $routerPath 的 redirect 中放行 '
        'RouteNames.${constant}Path');
  }

  final canEdit = newNames != null && edits.isNotEmpty;
  changes.edit(routeNamesPath, (_) => canEdit ? newNames : null,
      manualStep: '在 class RouteNames 中添加:\n$nameCode');
  if (!canEdit) {
    changes.edit(moduleRoutes == null ? routerPath : moduleRoutesPath, (_) => null,
        manualStep: "import '${project.packageUri(pagePath)}';\n"
            '在路由表中添加:\n${route.goRoute},');
    return;
  }
  for (final MapEntry(key: path, value: source) in edits.entries) {
    if (changes.exists(path)) {
      changes.edit(path, (_) => source, manualStep: '');
    } else {
      changes.create(path, source);
    }
  }
}

String _import(RiverpodConventions conventions, String source, String from, List<String> files) =>
    files.fold(source, (s, file) => conventions.addFileImport(s, from: from, file: file));

/// 路由名和路径不能与已有的重复；带参数的路由会先匹配到新路径时提醒调整顺序。
void _checkConflicts(ChangeSet changes, PageRoute route, Map<String, String> constants) {
  // 只有参数名不同的路径也算重复
  String shape(String path) => path.replaceAll(RegExp(r':\w+'), ':');
  for (final MapEntry(key: constant, :value) in constants.entries) {
    if (shape(value) == shape(route.path) || value == kebabCase(route.name)) {
      throw CliException('"$value" 已被 RouteNames.$constant 使用，请换一个页面名${route._suggestion}');
    }
    if (value.startsWith('/') && routeMatches(value, route.path)) {
      changes.note('⚠️ 已有的路由 RouteNames.$constant（$value）会先匹配到 ${route.path}，'
          '请把新增的 GoRoute 移到它前面');
    }
  }
}

/// 模块路由文件中的 `List<RouteBase>` 变量名。
String? _routesVariable(String source) =>
    RegExp(r'^\w[\w<>, ]*?\b(\w+)\s*=>?\s*(?:const\s*)?(?:<RouteBase>\s*)?\[', multiLine: true)
        .allMatches(maskSource(source))
        .where((m) => m[0]!.contains('RouteBase'))
        .firstOrNull?[1];

/// 项目是否按模块拆分路由：已有模块路由文件，或 app_router.dart 中的路由已经较多。
bool _splitsRoutes(FlutterProject project, String router) {
  final features = Directory(project.file('lib/features').path);
  final hasModuleRoutes = features.existsSync() &&
      features.listSync().whereType<Directory>().any((dir) => dir
          .listSync()
          .whereType<File>()
          .any((file) => file.path.endsWith('_routes.dart')));
  return hasModuleRoutes ||
      RegExp(r'\bGoRoute\s*\(').allMatches(maskSource(router)).length >= _splitThreshold;
}
