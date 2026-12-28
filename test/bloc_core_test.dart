import 'dart:io';

import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_codegen/change_set.dart';
import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_codegen/feature_support.dart';
import 'package:cli/cli_codegen/library_names.dart';
import 'package:cli/cli_codegen/source_editor.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Bloc 和 Riverpod 命令共用的底座：项目识别、参数解析、源码编辑和文件写入。
void main() {
  final bloc = projectTemplates['bloc']!;

  group('CommandArgs', () {
    test('parses kind, name and on / with / from in any order', () {
      final a = CommandArgs.parse(['model:user', 'with', 'a.json', 'on', 'account']);
      expect((a.kind, a.name, a.on, a.withFile, a.from), ('model', 'user', 'account', 'a.json', null));
      final b = CommandArgs.parse(['locales', 'assets/locales']);
      expect((b.kind, b.name), ('locales', null));
      expect(b.extra, ['assets/locales']);
    });

    test('rejects missing values, duplicates and unsafe module names', () {
      for (final rest in [
        <String>[],
        ['page:a', 'on'],
        ['page:a', 'on', 'x', 'on', 'y'],
        ['page:a', 'on', '../evil'],
        ['page:a', 'on', 'User'],
      ]) {
        expect(() => CommandArgs.parse(rest), throwsFormatException, reason: '$rest');
      }
      expect(() => CommandArgs.parse(['page:A']).requireName('页面名'), throwsFormatException);
      expect(() => CommandArgs.parse(['page']).requireName('页面名'), throwsFormatException);
      expect(() => CommandArgs.parse(['page:a', 'x']).rejectExtra(), throwsFormatException);
    });
  });

  test('naming helpers', () {
    expect(pascalCase('user_detail'), 'UserDetail');
    expect(camelCase('user_detail'), 'userDetail');
    expect(
      ['userName', 'user-name', 'UserName', 'HTTPCode', 'nick_name', r'$ref', '用户'].map(snakeCase),
      ['user_name', 'user_name', 'user_name', 'http_code', 'nick_name', 'ref', ''],
    );
  });

  test('maskSource keeps length and hides strings, comments and interpolation', () {
    const source = "f('}\${a['x}']}'); // }\n/* { /* } */ */ g(r'\\'); '''\n}''';";
    final masked = maskSource(source);
    expect(masked.length, source.length);
    expect(masked, isNot(contains('}')));
    expect(masked.replaceAll(RegExp(r'\s+'), ' ').trim(), 'f( ); g(r ); ;');
    expect('\n'.allMatches(masked).length, '\n'.allMatches(source).length);
  });

  group('addImport', () {
    const source = "import 'package:dio/dio.dart';\n\nimport 'package:app/a.dart';\n"
        "import 'package:app/c.dart';\nimport 'di.dart';\n\nvoid main() {}\n";

    test('inserts in alphabetical position inside its group', () {
      expect(addImport(source, 'package:app/b.dart', packageName: 'app'),
          contains("app/a.dart';\nimport 'package:app/b.dart';\nimport 'package:app/c.dart';"));
      expect(addImport(source, 'package:app/z.dart', packageName: 'app'),
          contains("app/c.dart';\nimport 'package:app/z.dart';\nimport 'di.dart';"));
    });

    test('creates a missing group, and skips existing uris and aliases', () {
      expect(addImport(source, 'dart:io', packageName: 'app'), startsWith("import 'dart:io';\n\n"));
      expect(addImport(source, 'package:dio/dio.dart', packageName: 'app'), source);
      expect(addImport(source, 'package:app/di.dart', packageName: 'app', aliases: ['di.dart']),
          source);
    });

    test('ignores imports inside comments and handles multi-line show', () {
      const s = "// import 'package:app/b.dart';\nimport 'package:app/a.dart'\n    show A;\n";
      expect(addImport(s, 'package:app/b.dart', packageName: 'app'),
          endsWith("    show A;\nimport 'package:app/b.dart';\n"));
    });

    test('does not rely on prefixed imports and stays below a library directive', () {
      const prefixed = "import '../di.dart' as di;\n";
      expect(addImport(prefixed, 'package:app/di.dart', packageName: 'app', aliases: ['../di.dart']),
          contains("import 'package:app/di.dart';"));
      expect(addImport('/// doc\nlibrary;\n\nclass A {}\n', 'package:app/b.dart', packageName: 'app'),
          "/// doc\nlibrary;\n\nimport 'package:app/b.dart';\n\nclass A {}\n");
    });

    test('adds a plain import when the existing one only shows some names', () {
      for (final (combinator, added) in [('show X', true), ('hide X', false)]) {
        final source = "import 'package:app/b.dart' $combinator;\n";
        final result = addImport(source, 'package:app/b.dart', packageName: 'app');
        expect(result.contains("import 'package:app/b.dart';"), added, reason: combinator);
      }
    });

    test('comments stay with the import they describe', () {
      String add(String source, String uri) => addImport(source, uri, packageName: 'app');
      expect(add("import 'package:app/a.dart'; // about a\n", 'package:app/b.dart'),
          "import 'package:app/a.dart'; // about a\nimport 'package:app/b.dart';\n");
      expect(add("import 'dart:io'; // io\n", 'package:app/b.dart'),
          "import 'dart:io'; // io\n\nimport 'package:app/b.dart';\n");
      expect(
          add("import 'package:app/a.dart';\n// about c\n// ignore: x\nimport 'package:app/c.dart';\n",
              'package:app/b.dart'),
          "import 'package:app/a.dart';\nimport 'package:app/b.dart';\n"
          "// about c\n// ignore: x\nimport 'package:app/c.dart';\n");
      // 文件头的注释留在最前面
      expect(add("// Copyright\n// ignore: x\nimport 'package:app/c.dart';\n", 'package:app/b.dart'),
          "// Copyright\nimport 'package:app/b.dart';\n// ignore: x\nimport 'package:app/c.dart';\n");
      expect(add("// ignore: x\nimport 'package:app/c.dart';\n", 'dart:io'),
          "import 'dart:io';\n\n// ignore: x\nimport 'package:app/c.dart';\n");
    });
  });

  group('classes', () {
    const routes = "abstract final class Routes {\n  static const home = '/home';\n"
        "  static String user(String id) => '/user/\$id';\n}\n";

    test('classHasMember only matches real members', () {
      expect(classHasMember(routes, 'Routes', 'home'), isTrue);
      expect(classHasMember(routes, 'Routes', 'user'), isTrue);
      expect(classHasMember(routes, 'Routes', 'id'), isFalse);
      expect(classHasMember(routes, 'Other', 'home'), isFalse);
    });

    test('memberDeclaration returns the signature without comments, values and bodies', () {
      const source = '''
class A {
  A(this.x) : y = 1 {
    load();
  }
  /// load();
  @override
  Future<void> load({
    int page = 1, // { page
  }) async {
    final inner = load;
  }
  final x = {'a': 1}, z = const <int>{};
  final int y;
  static const String home = '/home', user = '/user';
  int get total => x.length;
  bool operator ==(Object other) => other is A;
  Map<String, int> list(int a) => {for (final b in []) '\$b': a};
  void last() {}
}
''';
      String? find(String member) => memberDeclaration(source, 'A', member);
      expect(find('load'), '@override Future<void> load({ int page = 1, })');
      expect(find('home'), 'static const String home');
      expect(find('total'), 'int get total');
      expect(find('list'), 'Map<String, int> list(int a)');
      for (final member in ['x', 'y', 'z', 'user', 'last']) {
        expect(find(member), isNotNull, reason: member);
      }
      for (final member in ['inner', 'length', 'A', 'other', 'page', 'b']) {
        expect(find(member), isNull, reason: member);
      }
    });

    test('futureMethods lists the public async methods with their full parameters', () {
      const source = '''
class OrderRemoteDataSource {
  OrderRemoteDataSource(this._client);
  final ApiClient _client;
  static Future<void> warmUp() async {}
  /// Future<int> old() async => 1;
  Future<List<Order>> fetchList({required int page, String sort = 'desc'}) async {
    return [];
  }
  Future<void> export({
    String separator = ', "  "', // 分隔符

    /* 从 1 开始 */ int page = 1,
  }) async {}
  Future<Order> _parse(Object raw) async => throw 0;
  Future<T> send<T>(T value) async => value;
  Stream<int> watch() => const Stream.empty();
  @override
  Future<void> clear() => Future.value();
}
''';
      expect(futureMethods(source, 'OrderRemoteDataSource'), {
        'fetchList':
            "Future<List<Order>> fetchList({required int page, String sort = 'desc'})",
        'export': """Future<void> export({ String separator = ', "  "', int page = 1, })""",
        'clear': 'Future<void> clear()',
      });
    });

    test('constructorParameters needs a const constructor with named parameters only', () {
      Map<String, bool>? parameters(String constructor) =>
          constructorParameters('class AppErrorView extends A {\n  $constructor\n}\n', 'AppErrorView');
      expect(parameters('const AppErrorView({super.key, required this.error, this.message});'),
          {'key': false, 'error': true, 'message': false});
      expect(parameters('const AppErrorView();'), isEmpty);
      expect(parameters('AppErrorView({super.key});'), isNull);
      expect(parameters('const AppErrorView(this.error, {super.key});'), isNull);
      expect(parameters('const AppErrorView.small({super.key});'), isNull);
    });

    test('stringConstants reads compound declarations but not comments', () {
      const source = '''
abstract final class RouteNames {
  static const home = 'home', homePath = '/home';
  static const String me = "me";
  // static const old = 'old';
  static const count = 3;
}
const outside = 'x';
''';
      expect(stringConstants(source, 'RouteNames'), {'home': 'home', 'homePath': '/home', 'me': 'me'});
    });

    test('appendToClass appends before the closing brace', () {
      expect(appendToClass(routes, 'Routes', "  static const a = '/a';"),
          endsWith("\$id';\n  static const a = '/a';\n}\n"));
      expect(appendToClass('class A {}\n', 'A', '  int x = 0;', blankLine: true),
          'class A {\n  int x = 0;\n}\n');
      expect(appendToClass(routes, 'Missing', 'x'), isNull);
    });
  });

  group('appendGoRoute', () {
    test('appends to the top-level list of the bundled Bloc template', () {
      final source = bloc['lib/app/router/app_router.dart']!;
      final result = appendGoRoute(source, 'GoRoute(\n  path: Routes.order,\n)')!;
      expect(
          result,
          contains('        ],\n      ),\n      GoRoute(\n        path: Routes.order,\n'
              '      ),\n    ],\n  );'));
    });

    test('adds a missing trailing comma, keeps comments and supports typed lists', () {
      const source = 'final r = GoRouter(\n  routes: <RouteBase>[\n'
          '    GoRoute(routes: [a]) // tail ]\n  ],\n);\n';
      expect(
          appendGoRoute(source, 'B()'),
          'final r = GoRouter(\n  routes: <RouteBase>[\n'
          '    GoRoute(routes: [a]), // tail ]\n    B(),\n  ],\n);\n');
      expect(appendGoRoute('final r = GoRouter(routes: []);', 'B()'),
          'final r = GoRouter(routes: [\n  B(),\n]);');
    });

    test('follows a list variable in the same file', () {
      const router = 'final appRoutes = <RouteBase>[\n  GoRoute(path: a),\n];\n\n'
          'final router = GoRouter(routes: appRoutes);\n';
      expect(appendGoRoute(router, '...orderRoutes'),
          router.replaceFirst('GoRoute(path: a),\n', 'GoRoute(path: a),\n  ...orderRoutes,\n'));
      expect(appendToListVariable('List<int> get a => [];\n', 'a', 'x'), contains('x'));
      expect(appendToListVariable(router, 'missing', 'x'), isNull);
    });

    test('returns null when there is no single inline route table', () {
      expect(appendGoRoute(r'GoRouter(routes: $routes);', 'B()'), isNull);
      expect(appendGoRoute('void main() {}', 'B()'), isNull);
      expect(appendGoRoute('GoRouter(routes: []); GoRouter(routes: []);', 'B()'), isNull);
    });
  });

  group('addRegistration', () {
    String? add(String source, String type, String suffix) =>
        addRegistration(source, type: type, suffix: suffix, factory: (l) => '$type($l())');

    test('follows the cascade of the bundled Bloc template', () {
      final source = bloc['lib/app/di.dart']!;
      expect(
          add(source, 'OrderRepository', 'Repository'),
          contains('HomeRepository(getIt()))\n'
              '    ..registerLazySingleton<OrderRepository>(() => OrderRepository(getIt()))\n'
              '    // 全局 Bloc'));
      expect(
          add(source, 'OrderApi', 'Api'),
          contains('UserApi(getIt()))\n'
              '    ..registerLazySingleton<OrderApi>(() => OrderApi(getIt()))\n'));
      expect(add(source, 'HomeRepository', 'Repository'), source);
    });

    test('follows separate statements and their locator name', () {
      const source = 'final sl = GetIt.instance;\nvoid f(GetIt g) {\n'
          '  g.registerSingleton<AApi>(AApi());\n}\n';
      expect(add(source, 'BApi', 'Api'),
          contains('(AApi());\n  g.registerLazySingleton<BApi>(() => BApi(g()));\n}'));
    });

    test('uses the declared instance name in cascades', () {
      const source = 'final sl = GetIt.instance;\nvoid f() {\n'
          '  sl..registerSingleton<AApi>(AApi());\n}\n';
      expect(add(source, 'BApi', 'Api'),
          contains('(AApi())\n    ..registerLazySingleton<BApi>(() => BApi(sl()));'));
    });

    test('uses the full receiver expression', () {
      String wrap(String body) => 'void f(GetIt sl) {\n$body\n}\n';
      expect(add(wrap('  GetIt.I.registerSingleton<AApi>(AApi());'), 'BApi', 'Api'),
          contains('  GetIt.I.registerLazySingleton<BApi>(() => BApi(GetIt.I()));'));
      expect(add(wrap('  sl\n    ..registerSingleton<AApi>(AApi());'), 'BApi', 'Api'),
          contains('    ..registerLazySingleton<BApi>(() => BApi(sl()));'));
      expect(add('void f() => GetIt.instance..registerSingleton<AApi>(AApi());\n', 'BApi', 'Api'),
          contains('() => BApi(GetIt.instance())'));
    });

    test('never lands inside branches, callbacks or an unbraced if', () {
      const branch = 'void f() {\n  sl.registerSingleton<B>(B());\n'
          '  if (mock) {\n    sl.registerSingleton<AApi>(M());\n  } else {\n'
          '    sl.registerSingleton<AApi>(AApi());\n  }\n}\n';
      expect(add(branch, 'BApi', 'Api'),
          contains('(B());\n  sl.registerLazySingleton<BApi>(() => BApi(sl()));\n  if (mock) {'));
      for (final source in [
        'void f() {\n  if (mock) sl.registerSingleton<AApi>(AApi());\n}\n',
        'void f() {\n  if (mock) sl..registerSingleton<AApi>(AApi());\n}\n',
        'void f() {\n  sl.pushNewScope(init: (s) {\n    s.registerSingleton<AApi>(AApi());\n  });\n}\n',
        'void f() {\n  try {\n    sl.registerSingleton<AApi>(AApi());\n  } catch (_) {}\n}\n',
      ]) {
        expect(add(source, 'BApi', 'Api'), isNull, reason: source);
      }
    });

    test('recognises registrations without a type argument', () {
      const source = 'void f() {\n  sl\n    ..registerLazySingleton(() => AApi(sl()))\n'
          '    ..registerSingleton(CApi());\n}\n';
      expect(add(source, 'AApi', 'Api'), source);
      expect(add(source, 'CApi', 'Api'), source);
      expect(add(source, 'BApi', 'Api'), contains('(CApi())\n    ..registerLazySingleton<BApi>'));
    });

    test('infers the type from tear-offs and named constructors', () {
      const source = 'void f() {\n  sl.registerLazySingleton(AApi.new);\n'
          '  sl.registerLazySingleton(() => CApi.create(sl()));\n}\n';
      expect(add(source, 'AApi', 'Api'), source);
      expect(add(source, 'CApi', 'Api'), source);
    });

    test('leaves a type that is mentioned but not recognised to the user', () {
      const source = 'void f() {\n  final BApi api = make();\n  sl.registerSingleton(api);\n'
          '  sl.registerSingleton<AApi>(AApi());\n}\n';
      expect(add(source, 'BApi', 'Api'), isNull);
      expect(add(source, 'CApi', 'Api'), isNotNull);
    });

    test('ignores register methods of other packages', () {
      const source = 'void f() {\n  sl.registerSingleton<AApi>(AApi());\n'
          '  Hive.registerAdapter<XApi>(XApi());\n}\n';
      expect(add(source, 'BApi', 'Api'),
          contains('(AApi());\n  sl.registerLazySingleton<BApi>(() => BApi(sl()));\n  Hive.'));
    });

    test('does not follow registrations that replace earlier ones', () {
      const main = 'void f() {\n  sl.registerSingleton<AApi>(AApi());\n}\n';
      const added = '(AApi());\n  sl.registerLazySingleton<BApi>(() => BApi(sl()));\n}\n';
      for (final other in [
        'void logout() {\n  sl.registerSingleton<AApi>(AApi());\n}\n',
        'void logout() {\n  sl.unregister<CApi>();\n  sl.registerSingleton<CApi>(CApi());\n}\n',
        'Future<void> logout() async {\n  await sl.reset();\n  sl.registerSingleton<CApi>(CApi());\n}\n',
      ]) {
        final result = add('$main$other', 'BApi', 'Api');
        expect(result, allOf(contains(added), endsWith(other)));
      }
      // 只有一个注册函数时，先 reset 也要能追加
      expect(add('void f() {\n  sl.reset();\n  sl.registerSingleton<AApi>(AApi());\n}\n', 'BApi', 'Api'),
          contains(added));
    });

    test('skips scopes and registrations of substitutes', () {
      const main = 'void f() {\n  sl.registerSingleton<AApi>(AApi());\n}\n';
      const added = '(AApi());\n  sl.registerLazySingleton<BApi>(() => BApi(sl()));\n}\n';
      for (final (source, expected) in [
        ('${main}void g() {\n  sl.pushNewScope();\n  sl.registerSingleton<CApi>(CApi());\n}\n', added),
        ('void mock() {\n  sl.registerSingleton<AApi>(MockAApi());\n}\n$main', added),
        // 分不清哪个是正式的
        (
          'void mock() {\n  sl.registerSingleton<AApi>(MockAApi());\n}\n'
              'void f() {\n  sl.registerSingleton<AApi>(AApiImpl());\n}\n',
          null
        ),
      ]) {
        final result = add(source, 'BApi', 'Api');
        expect(result, expected == null ? isNull : contains(expected));
      }
    });

    test('trailing comments stay on their line', () {
      expect(add('void f() {\n  sl.registerSingleton<AApi>(AApi()); // a\n}\n', 'BApi', 'Api'),
          contains('(AApi()); // a\n  sl.registerLazySingleton<BApi>'));
      expect(
          add('void f() {\n  sl\n    ..registerSingleton<AApi>(AApi()) // a\n    ..registerSingleton<C>(C());\n}\n',
              'BApi', 'Api'),
          contains('(AApi()) // a\n    ..registerLazySingleton<BApi>(() => BApi(sl()))\n    ..register'));
    });

    test('injectRegistration only fills in an empty argument list', () {
      String? inject(String source) =>
          injectRegistration(source, type: 'A', factory: (l) => 'A($l())');
      expect(inject('void f() {\n  GetIt.I.registerLazySingleton<A>(() => A());\n}\n'),
          contains('<A>(() => A(GetIt.I()))'));
      const done = 'void f() {\n  sl..registerLazySingleton<A>(() => A(sl(), 1));\n}\n';
      expect(inject(done), done);
      expect(inject('void f() {\n  sl.registerLazySingleton<A>(A.new);\n}\n'), isNull);
    });

    test('returns null when nothing is registered yet', () {
      expect(add('void configureDependencies() {}', 'BApi', 'Api'), isNull);
    });
  });

  test('addExport adds to an existing section, keeps order, or creates a section', () {
    final source = bloc['lib/models/models.dart']!;
    expect(addExport(source, 'auth/login_info.dart', section: 'auth'),
        contains("// auth\nexport 'auth/login_info.dart';\nexport 'auth/login_request.dart';"));
    expect(addExport(source, 'user/zone.dart', section: 'user'),
        endsWith("export 'user/user_gender.dart';\nexport 'user/zone.dart';\n"));
    expect(addExport(source, 'order/order.dart', section: 'order'),
        endsWith("user_gender.dart';\n\n// order\nexport 'order/order.dart';\n"));
    expect(addExport(source, 'user/user.dart', section: 'user'), source);
    expect(addExport('', 'a/a.dart', section: 'a'), "// a\nexport 'a/a.dart';\n");
  });

  test('addSortedExport keeps the order and skips existing exports', () {
    const index = "library;\n\nexport 'auth_api.dart';\nexport 'user_api.dart';\n";
    expect(addSortedExport(index, 'order_api.dart'),
        "library;\n\nexport 'auth_api.dart';\nexport 'order_api.dart';\nexport 'user_api.dart';\n");
    expect(addSortedExport(index, 'user_api.dart'), index);
    expect(addSortedExport('library;\n', 'a.dart'), contains("export 'a.dart';\n"));
  });

  test('libraryNames contains framework, package and SDK types, but no common business names', () {
    expect(
        libraryNames,
        containsAll(['ConnectionState', 'FormState', 'ScrollView', 'Options', 'GoRouterState', //
          'File', 'Locale', 'Point']));
    for (final name in ['home', 'user', 'order', 'cart', 'login', 'setting', 'profile', 'message',
      'product', 'address', 'payment', 'item', 'category', 'detail', 'about', 'feedback', 'wallet']) {
      if (name != 'feedback') expect(libraryNames, isNot(contains(pascalCase(name))));
      for (final suffix in ['State', 'Status', 'Cubit', 'Bloc', 'Page', 'Repository', 'Api']) {
        expect(libraryNames, isNot(contains('${pascalCase(name)}$suffix')));
      }
    }
  });

  group('files', () {
    late Directory temp;

    setUp(() => temp = Directory.systemTemp.createTempSync('bloc_core_test_'));
    tearDown(() => temp.deleteSync(recursive: true));

    String read(String path) => File(p.join(temp.path, path)).readAsStringSync();

    void write(String path, String content) => File(p.join(temp.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);

    FlutterProject project() {
      write('pubspec.yaml', 'name: shop\ndependencies:\n  flutter_bloc: any\n');
      return FlutterProject.require(temp, {ProjectType.bloc});
    }

    test('FlutterProject.find recognises Bloc projects from a sub directory', () {
      expect(FlutterProject.find(temp), isNull);
      project();
      final sub = Directory(p.join(temp.path, 'lib', 'x'))..createSync(recursive: true);
      final found = FlutterProject.find(sub)!;
      expect(found.packageName, 'shop');
      expect(found.type, ProjectType.bloc);
      expect(p.equals(found.root.path, temp.path), isTrue);
      expect(found.packageUri('lib/api/a.dart'), 'package:shop/api/a.dart');

      write('pubspec.yaml', 'name: shop\ndependencies:\n  flutter_bloc: any\n  get: any\n');
      expect(FlutterProject.find(temp)!.type, ProjectType.getx);
      expect(() => FlutterProject.require(temp, {ProjectType.bloc}), throwsA(isA<CliException>()));
    });

    test('FlutterProject.type follows the dependencies', () {
      for (final (dependency, type) in [
        ('get', ProjectType.getx),
        ('flutter_bloc', ProjectType.bloc),
        ('flutter_riverpod', ProjectType.riverpod),
        ('hooks_riverpod', ProjectType.riverpod),
        ('dio', null),
      ]) {
        write('pubspec.yaml', 'name: shop\ndependencies:\n  $dependency: any\n');
        expect(FlutterProject.find(temp)!.type, type, reason: dependency);
      }
    });

    test('ChangeSet asks before overwriting and writes nothing when refused', () {
      final changes = ChangeSet(project());
      write('lib/a.dart', 'old');
      changes
        ..create('lib/a.dart', 'new')
        ..create('lib/b.dart', 'b');
      expect(changes.apply(confirm: (_) => false), isFalse);
      expect(read('lib/a.dart'), 'old');
      expect(File(p.join(temp.path, 'lib/b.dart')).existsSync(), isFalse);
      expect(changes.apply(confirm: (_) => true), isTrue);
      expect(read('lib/a.dart'), 'new');
    });

    test('ChangeSet edits keep CRLF, chain, and turn missing anchors into manual steps', () {
      final changes = ChangeSet(project());
      write('lib/a.dart', 'x\r\n');
      changes
        ..edit('lib/a.dart', (s) => '${s}y\n', manualStep: '-')
        ..edit('lib/a.dart', (s) => '${s}z\n', manualStep: '-')
        ..edit('lib/a.dart', (s) => null, manualStep: 'add it')
        ..edit('lib/missing.dart', (s) => s, manualStep: 'create it');
      expect(changes.apply(confirm: (_) => fail('edits need no confirmation')), isTrue);
      expect(read('lib/a.dart'), 'x\r\ny\r\nz\r\n');
      expect(changes.manualSteps, ['lib/a.dart\nadd it', 'lib/missing.dart\ncreate it']);
    });

    test('ChangeSet restores everything when a write fails', () {
      final changes = ChangeSet(project());
      write('lib/a.dart', 'old');
      write('lib/blocked', 'a file, not a directory');
      changes
        ..create('lib/a.dart', 'new')
        ..create('lib/n.dart', 'n')
        ..create('lib/x/y/n.dart', 'n')
        ..create('lib/blocked/b.dart', 'b');
      expect(() => changes.apply(confirm: (_) => true), throwsA(isA<CliException>()));
      expect(read('lib/a.dart'), 'old');
      expect(File(p.join(temp.path, 'lib/n.dart')).existsSync(), isFalse);
      expect(Directory(p.join(temp.path, 'lib/x')).existsSync(), isFalse);
    });

    test('ChangeSet reports a read-only file without crashing while restoring', () {
      final changes = ChangeSet(project());
      write('lib/a.dart', 'old');
      write('lib/b.dart', 'old');
      Process.runSync('chmod', ['444', p.join(temp.path, 'lib/b.dart')]);
      changes
        ..create('lib/a.dart', 'new')
        ..create('lib/b.dart', 'new');
      expect(
          () => changes.apply(confirm: (_) => true),
          throwsA(
              isA<CliException>().having((e) => e.message, 'message', startsWith('写入失败，已还原'))));
      expect(read('lib/a.dart'), 'old');
    }, skip: Platform.isWindows ? 'chmod is not available on Windows' : null);
  });
}
