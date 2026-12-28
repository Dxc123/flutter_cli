import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_bloc/bloc_project.dart';
import 'package:cli/cli_create_project/create_project.dart';
import 'package:cli/cli_create_project/init_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/template_renderer.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:cli/utils/cli_confirm.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// 只记录命令和执行目录的假 runner。
class FakeRunner implements CommandRunner {
  FakeRunner({this.failOn});

  /// 参数中包含该值的命令返回失败
  final String? failOn;
  final commands = <String>[];
  final directories = <String?>{};

  @override
  Future<int> run(String executable, List<String> arguments, {String? workingDirectory}) async {
    commands.add([executable, ...arguments].join(' '));
    directories.add(workingDirectory);
    return arguments.contains(failOn) ? 1 : 0;
  }

  @override
  Future<String?> capture(String executable, List<String> arguments,
      {String? workingDirectory}) async {
    directories.add(workingDirectory);
    return jsonEncode({'frameworkVersion': '3.41.6'});
  }
}

const _environment = 'environment:\n  sdk: ^3.8.0\n';

/// Flutter 3.41 `flutter create` 的 pubspec.yaml（删减了部分注释）。
const counterPubspec = '''
name: shop
description: "A new Flutter project."
publish_to: 'none' # Remove this line if you wish to publish to pub.dev
version: 1.0.0+1

environment:
  sdk: ^3.11.0

dependencies:
  flutter:
    sdk: flutter

  # The following adds the Cupertino Icons font to your application.
  cupertino_icons: ^1.0.8

dev_dependencies:
  flutter_test:
    sdk: flutter

  flutter_lints: ^6.0.0

# The following section is specific to Flutter packages.
flutter:

  # The following line ensures that the Material Icons font is included.
  uses-material-design: true

  # To add assets to your application, add an assets section, like this:
  # assets:
  #   - images/a_dot_burr.jpeg
''';

/// Flutter 3.41 `flutter create` 的原文
const counterMain = r'''
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        // This is the theme of your application.
        //
        // TRY THIS: Try running your application with "flutter run". You'll see
        // the application has a purple toolbar. Then, without quitting the app,
        // try changing the seedColor in the colorScheme below to Colors.green
        // and then invoke "hot reload" (save your changes or press the "hot
        // reload" button in a Flutter-supported IDE, or press "r" if you used
        // the command line to start the app).
        //
        // Notice that the counter didn't reset back to zero; the application
        // state is not lost during the reload. To reset the state, use hot
        // restart instead.
        //
        // This works for code too, not just values: Most code changes can be
        // tested with just a hot reload.
        colorScheme: .fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const MyHomePage(title: 'Flutter Demo Home Page'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int _counter = 0;

  void _incrementCounter() {
    setState(() {
      // This call to setState tells the Flutter framework that something has
      // changed in this State, which causes it to rerun the build method below
      // so that the display can reflect the updated values. If we changed
      // _counter without calling setState(), then the build method would not be
      // called again, and so nothing would appear to happen.
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    // This method is rerun every time setState is called, for instance as done
    // by the _incrementCounter method above.
    //
    // The Flutter framework has been optimized to make rerunning build methods
    // fast, so that you can just rebuild anything that needs updating rather
    // than having to individually change instances of widgets.
    return Scaffold(
      appBar: AppBar(
        // TRY THIS: Try changing the color here to a specific color (to
        // Colors.amber, perhaps?) and trigger a hot reload to see the AppBar
        // change color while the other colors stay the same.
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        // Here we take the value from the MyHomePage object that was created by
        // the App.build method, and use it to set our appbar title.
        title: Text(widget.title),
      ),
      body: Center(
        // Center is a layout widget. It takes a single child and positions it
        // in the middle of the parent.
        child: Column(
          // Column is also a layout widget. It takes a list of children and
          // arranges them vertically. By default, it sizes itself to fit its
          // children horizontally, and tries to be as tall as its parent.
          //
          // Column has various properties to control how it sizes itself and
          // how it positions its children. Here we use mainAxisAlignment to
          // center the children vertically; the main axis here is the vertical
          // axis because Columns are vertical (the cross axis would be
          // horizontal).
          //
          // TRY THIS: Invoke "debug painting" (choose the "Toggle Debug Paint"
          // action in the IDE, or press "p" in the console), to see the
          // wireframe for each widget.
          mainAxisAlignment: .center,
          children: [
            const Text('You have pushed the button this many times:'),
            Text(
              '$_counter',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
''';

const counterTest = '''
// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:shop/main.dart';

void main() {
  testWidgets('Counter increments smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that our counter starts at 0.
    expect(find.text('0'), findsOneWidget);
    expect(find.text('1'), findsNothing);

    // Tap the '+' icon and trigger a frame.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    // Verify that our counter has incremented.
    expect(find.text('0'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
''';

const counterAnalysis = '''
# This file configures the analyzer, which statically analyzes Dart code to
# check for errors, warnings, and lints.
#
# The issues identified by the analyzer are surfaced in the UI of Dart-enabled
# IDEs (https://dart.dev/tools#ides-and-editors). The analyzer can also be
# invoked from the command line by running `flutter analyze`.

# The following line activates a set of recommended lints for Flutter apps,
# packages, and plugins designed to encourage good coding practices.
include: package:flutter_lints/flutter.yaml

linter:
  # The lint rules applied to this project can be customized in the
  # section below to disable rules from the `package:flutter_lints/flutter.yaml`
  # included above or to enable additional rules. A list of all available lints
  # and their documentation is published at https://dart.dev/lints.
  #
  # Instead of disabling a lint rule for the entire project in the
  # section below, it can also be suppressed for a single line of code
  # or a specific dart file by using the `// ignore: name_of_lint` and
  # `// ignore_for_file: name_of_lint` syntax on the line or in the file
  # producing the lint.
  rules:
    # avoid_print: false  # Uncomment to disable the `avoid_print` rule
    # prefer_single_quotes: true  # Uncomment to enable the `prefer_single_quotes` rule

# Additional information about this file can be found at
# https://dart.dev/guides/language/analysis-options
''';

void main() {
  late Directory temp;
  late Directory project;
  late String flutter; // 位于 fvm 缓存目录结构中的假 flutter
  final bloc = renderTemplates(projectTemplates['bloc']!, projectName: 'shop', db: false);

  File file(String path) => File(p.join(project.path, path));
  String read(String path) => file(path).readAsStringSync();
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  Map pubspec() => loadYaml(read('pubspec.yaml')) as Map;

  /// 项目目录下全部文件的内容，用于确认没有任何改动
  Map<String, String> snapshot() => {
        for (final f in project.listSync(recursive: true).whereType<File>())
          p.relative(f.path, from: project.path): f.readAsStringSync(),
      };

  setUp(() {
    temp = Directory.systemTemp.createTempSync('init_project_test_');
    project = Directory(p.join(temp.path, 'shop'))..createSync();
    flutter = p.join(temp.path, 'fvm', 'versions', '3.41.6', 'bin', 'flutter');
    File(flutter).createSync(recursive: true);
    write('pubspec.yaml', counterPubspec);
    write('lib/main.dart', counterMain);
    write('test/widget_test.dart', counterTest);
    write('analysis_options.yaml', counterAnalysis);
    write('README.md', '# my shop\n');
    write('.gitignore', 'build/\n');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Future<bool> init(
    FakeRunner runner, {
    ProjectType type = ProjectType.bloc,
    Directory? directory,
    bool db = true,
    bool pub = true,
    Confirm? confirm,
  }) =>
      initProject(
        type: type,
        directory: directory ?? project,
        flutter: flutter,
        db: db,
        pub: pub,
        confirm: confirm ?? (message) => fail('不应询问: $message'),
        runner: runner,
        which: (_) => null,
        environment: const {},
      );

  group('default counter project', () {
    test('gets the template without asking and runs codegen in the project', () async {
      final runner = FakeRunner();
      expect(await init(runner), isTrue);

      for (final MapEntry(key: path, value: content) in bloc.entries) {
        expect(read(path), path == 'README.md' ? '# my shop\n' : content, reason: path);
      }
      expect(read('.gitignore'), allOf(startsWith('build/\n'), contains('.env.*')));
      expect(jsonDecode(read('.fvmrc')), {'flutter': '3.41.6'});
      expect(runner.commands, [
        '$flutter pub get',
        '$flutter gen-l10n',
        'dart run build_runner build',
      ]);
      expect(runner.directories, {project.path});
    });

    test('pubspec keeps its comments and gets everything the template needs', () async {
      await init(FakeRunner());
      final yaml = pubspec();
      expect(yaml['dependencies'], {
        'flutter': {'sdk': 'flutter'},
        'cupertino_icons': '^1.0.8',
        ...projectDependencies(ProjectType.bloc, db: true),
      });
      expect(yaml['dev_dependencies'], {
        'flutter_test': {'sdk': 'flutter'},
        'flutter_lints': '^6.0.0',
        ...projectDevDependencies(ProjectType.bloc, db: true),
      });
      expect(yaml['flutter'], {
        'uses-material-design': true,
        'assets': ['assets/images/', 'assets/icons/'],
        'generate': true,
      });
      for (final line in counterPubspec.split('\n').where((l) => l.contains('#'))) {
        expect(read('pubspec.yaml'), contains(line));
      }
    });

    test('GetX without db adds neither Isar nor gen-l10n', () async {
      final runner = FakeRunner();
      expect(await init(runner, type: ProjectType.getx, db: false), isTrue);
      expect(read('pubspec.yaml'), isNot(contains('isar')));
      expect(pubspec()['flutter'], isNot(contains('generate')));
      expect(file('lib/core/database').existsSync(), isFalse);
      expect(runner.commands, isNot(contains('$flutter gen-l10n')));
    });

    test('recognises the sample written by older Flutter versions', () async {
      write(
          'lib/main.dart',
          counterMain
              .replaceAll('const MyApp({super.key});', 'const MyApp({Key? key}) : super(key: key);')
              .replaceAll('colorScheme: .fromSeed(seedColor: Colors.deepPurple)',
                  'primarySwatch: Colors.blue')
              .replaceAll('mainAxisAlignment: .center', 'mainAxisAlignment: MainAxisAlignment.center')
              .replaceAll('children: [', 'children: <Widget>[')
              .replaceAll('headlineMedium', 'headline4'));
      expect(await init(FakeRunner(), pub: false), isTrue);
      expect(read('lib/main.dart'), bloc['lib/main.dart']);
    });

    test('recognises the default excludes of Flutter 3.47+, but not edited ones', () async {
      String withExcludes(List<String> dirs) => counterAnalysis.replaceFirst('linter:\n',
          'analyzer:\n  exclude:\n${[for (final dir in dirs) '    - $dir/**\n'].join()}\nlinter:\n');
      Directory(p.join(project.path, 'ios')).createSync();
      Directory(p.join(project.path, 'web')).createSync();
      for (final (dirs, untouched) in [
        (['build', 'android', 'ios', 'web', 'windows', 'macos', 'linux'], true),
        (['build', 'ios', 'web'], true),
        (['build', 'ios'], false),
        (['build', 'ios', 'web', 'lib/legacy'], false),
      ]) {
        write('analysis_options.yaml', withExcludes(dirs));
        expect(read('analysis_options.yaml'), contains('exclude:'));
        var asked = 0;
        expect(await init(FakeRunner(), pub: false, confirm: (_) => ++asked > 0), isTrue);
        expect(asked, untouched ? 0 : 1, reason: '$dirs');
      }
    });

    test('recognises the sample written by flutter create --empty', () async {
      write('lib/main.dart', '''
import 'package:flutter/material.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text('Hello World!'),
        ),
      ),
    );
  }
}
''');
      expect(await init(FakeRunner(), pub: false), isTrue);
      expect(read('lib/main.dart'), bloc['lib/main.dart']);
    });
  });

  test('asks before replacing a sample that contains any line written by the user', () async {
    for (final (path, content) in [
      ('lib/main.dart', '$counterMain\n// final api = LegacyApi(baseUrl);\n'),
      ('lib/main.dart', counterMain.replaceAll('_counter++', '_counter--')),
      ('test/widget_test.dart', '$counterTest// TODO: 登录\n'),
      ('analysis_options.yaml', '$counterAnalysis\nformatter:\n  page_width: 100\n'),
    ]) {
      write('lib/main.dart', counterMain);
      write('test/widget_test.dart', counterTest);
      write('analysis_options.yaml', counterAnalysis);
      write(path, content);
      final before = snapshot();
      var asked = 0;
      await expectLater(
          () => init(FakeRunner(), confirm: (_) => ++asked < 0), prints(contains('  - $path')));
      expect(asked, 1, reason: path);
      expect(snapshot(), before);
    }
  });

  group('project with user files', () {
    // 从计数器示例改出来的入口：保留了 MyApp 和 _incrementCounter，但已经有用户内容
    final userMain = counterMain.replaceAll('You have pushed the button this many times:', '已点击');

    setUp(() {
      write('lib/main.dart', userMain);
      write('analysis_options.yaml', 'include: package:flutter_lints/flutter.yaml\n');
      write('lib/pages/cart.dart', 'class Cart {}\n');
      write('AGENTS.md', 'my rules\n');
      write('.env.dev.json', '{"API_BASE_URL": "http://10.0.0.2"}');
    });

    test('refusing changes nothing and runs nothing', () async {
      final before = snapshot();
      final runner = FakeRunner();
      var asked = 0;
      final ok = await init(runner, confirm: (_) {
        asked++;
        return false;
      });
      expect(ok, isTrue);
      expect(asked, 1);
      expect(snapshot(), before);
      expect(runner.commands, isEmpty);
    });

    test('accepting replaces conflicts but keeps docs and other files', () async {
      var asked = 0;
      final ok = await init(FakeRunner(), confirm: (_) {
        asked++;
        return true;
      });
      expect(ok, isTrue);
      expect(asked, 1);
      expect(read('lib/main.dart'), bloc['lib/main.dart']);
      expect(read('analysis_options.yaml'), bloc['analysis_options.yaml']);
      expect(read('lib/pages/cart.dart'), 'class Cart {}\n');
      expect(read('README.md'), '# my shop\n');
      expect(read('AGENTS.md'), 'my rules\n');
      expect(read('.env.dev.json'), contains('10.0.0.2'));
    });

    test('a failing write restores every file', () async {
      write('lib/app', 'a file where the template needs a directory');
      final before = snapshot();
      final runner = FakeRunner();
      await expectLater(
          init(runner, confirm: (_) => true), throwsA(isA<BlocCliException>()));
      expect(snapshot(), before);
      expect(runner.commands, isEmpty);
    });
  });

  test('running it again needs no confirmation and changes nothing', () async {
    await init(FakeRunner());
    final before = snapshot();
    expect(await init(FakeRunner()), isTrue);
    expect(snapshot(), before);
  });

  group('pubspec.yaml', () {
    test('existing constraints and assets are preserved', () async {
      write('pubspec.yaml', '''
name: shop
environment:
  sdk: ^3.8.0
dependencies:
  flutter:
    sdk: flutter
  dio: 5.4.0 # pinned
  intl:
  build_runner: ^2.3.0
  go_router:
    git: https://example.com/go_router.git
dev_dependencies:
  flutter_test:
    sdk: flutter
  json_serializable: ^6.7.0
flutter:
  assets:
    - assets/data/ # mine
  generate: false
''');
      expect(await init(FakeRunner()), isTrue);
      final yaml = pubspec();
      final deps = yaml['dependencies'] as Map;
      expect(deps['dio'], '5.4.0');
      expect(deps['intl'], isNull);
      expect(deps['go_router'], {'git': 'https://example.com/go_router.git'});
      expect(deps['flutter_bloc'], '^9.1.1');
      final devDeps = yaml['dev_dependencies'] as Map;
      expect(devDeps['json_serializable'], '^6.7.0');
      expect(devDeps, contains('bloc_test'));
      expect(devDeps, isNot(contains('build_runner')), reason: '已在 dependencies 中');
      expect(yaml['flutter'], {
        'uses-material-design': true,
        'generate': true,
        'assets': ['assets/data/', 'assets/images/', 'assets/icons/'],
      });
      expect(read('pubspec.yaml'), allOf(contains('5.4.0 # pinned'), contains('# mine')));
    });

    test('asset directories are merged into every list style', () {
      const icons = {
        'path': 'assets/icons/',
        'flavors': ['dev'],
      };
      for (final (assets, expected) in [
        ('[]', ['assets/images/', 'assets/icons/']),
        ('[a.png]', ['a.png', 'assets/images/', 'assets/icons/']),
        ('[{path: assets/icons/, flavors: [dev]}]', [icons, 'assets/images/']),
        ('[\n    a.png,\n    b.png,\n  ]', ['a.png', 'b.png', 'assets/images/', 'assets/icons/']),
        ('\n  - assets/icons/', ['assets/icons/', 'assets/images/']),
        (
          '\n    - path: assets/icons/\n      flavors:\n        - dev\n\n  # 字体',
          ['assets/images/', icons]
        ),
      ]) {
        final merged = mergePubspec(
          'name: shop\nflutter:\n  assets: $assets\n  uses-material-design: true\n',
          dependencies: const {},
          devDependencies: const {},
          generateL10n: false,
        );
        final flutter = (loadYaml(merged) as Map)['flutter'];
        expect(flutter, {'uses-material-design': true, 'assets': expected}, reason: merged);
      }
    });

    test('new entries go to the end of their section, comments stay with their package', () {
      const head = 'name: shop\ndependencies:\n  flutter:\n    sdk: flutter\n'
          '  # 锁定：1.3 在 Android 上崩溃\n  http: 1.2.0 # keep\n';
      const tail = '\n  # 末尾的注释\n\ndev_dependencies:\n  json_annotation: 4.8.1\n\n'
          'flutter:\n  # icons\n  uses-material-design: true\n  # fonts:\n';
      final merged = mergePubspec(
        '$head$tail',
        dependencies: const {
          'dio': '^5.0.0',
          'json_annotation': '^4.12.0',
          'args': '>=1.0.0 <3.0.0',
        },
        devDependencies: const {
          'http': 'any',
          'flutter_test': {'sdk': 'flutter'},
        },
        generateL10n: true,
      );
      expect(
          merged,
          "$head  dio: ^5.0.0\n  args: '>=1.0.0 <3.0.0'\n"
          '\n  # 末尾的注释\n\ndev_dependencies:\n  json_annotation: 4.8.1\n'
          '  flutter_test:\n    sdk: flutter\n\n'
          'flutter:\n  # icons\n  uses-material-design: true\n'
          '  assets:\n    - assets/images/\n    - assets/icons/\n  generate: true\n  # fonts:\n');
    });

    test('comments, aliases and the order of other sections are left alone', () {
      String merge(String source) => mergePubspec(source,
          dependencies: const {'dio': 'any'},
          devDependencies: const {'bloc_test': 'any'},
          generateL10n: false);
      const flutter = 'flutter:\n  uses-material-design: true\n  assets:\n'
          '    - assets/images/\n    - assets/icons/\n';

      // 缺少的区块加在文件末尾，不插到其他区块和它的注释之间
      const noDev = 'name: shop\ndependencies:\n  http: any\n\n# 资源\n$flutter\n# end\n';
      expect(merge(noDev),
          '${noDev.replaceFirst('http: any\n', 'http: any\n  dio: any\n')}\ndev_dependencies:\n  bloc_test: any\n');
      expect(merge('name: shop\n$flutter...\n'),
          'name: shop\n$flutter\ndependencies:\n  dio: any\n\ndev_dependencies:\n  bloc_test: any\n...\n');

      // 别名、缩进更深的注释
      const alias = 'name: shop\ndependencies:\n  flutter: &sdk\n    sdk: flutter\n'
          '  flutter_localizations: *sdk\ndev_dependencies:\n  flutter_test: *sdk\n'
          '    # path: ../x\n\n    # more\n\n  # note\n$flutter';
      expect(
          merge(alias),
          alias
              .replaceFirst('localizations: *sdk\n', 'localizations: *sdk\n  dio: any\n')
              .replaceFirst('    # more\n', '    # more\n  bloc_test: any\n'));

      // 单行、多行的 [a, b] 保留其中的注释
      expect(
          merge('name: shop\nflutter:\n  uses-material-design: true\n'
              '  assets: [\n    a.png, # a\n    b.png, # b\n  ]\n'),
          contains('  assets: [\n    a.png, # a\n    b.png, assets/images/, assets/icons/, # b\n  ]\n'));
    });

    test('warns about runtime packages that are only dev dependencies', () async {
      write('pubspec.yaml',
          counterPubspec.replaceFirst('dev_dependencies:\n', 'dev_dependencies:\n  json_annotation: any\n'));
      await expectLater(() => init(FakeRunner()),
          prints(contains('json_annotation，请在 pubspec.yaml 中把它从 dev_dependencies 移到 dependencies')));
      expect(pubspec()['dependencies'], isNot(contains('json_annotation')));
    });

    for (final (name, source) in [
      (
        'null sections',
        'name: shop\ndependencies:\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n'
            'flutter:\n  # uses-material-design: true\n'
      ),
      ('missing sections', 'name: shop\ndependencies:\n  flutter:\n    sdk: flutter\n'),
      (
        'null dev_dependencies and assets, no final newline',
        'name: shop\ndependencies:\n  flutter: {sdk: flutter}\ndev_dependencies:\n'
            'flutter:\n  uses-material-design: true\n  assets:'
      ),
    ]) {
      test('handles $name', () async {
        write('pubspec.yaml', '$_environment$source');
        expect(await init(FakeRunner()), isTrue);
        final yaml = pubspec();
        expect(yaml['name'], 'shop');
        expect(yaml['dependencies'], {
          'flutter': {'sdk': 'flutter'},
          ...projectDependencies(ProjectType.bloc, db: true),
        });
        expect(yaml['dev_dependencies'], {
          'flutter_test': {'sdk': 'flutter'},
          'flutter_lints': '^6.0.0',
          ...projectDevDependencies(ProjectType.bloc, db: true),
        });
        expect(yaml['flutter'], {
          'uses-material-design': true,
          'assets': ['assets/images/', 'assets/icons/'],
          'generate': true,
        });
      });
    }
  });

  group('refuses', () {
    Matcher failsWith(List<Object> parts) => throwsA(
        isA<BlocCliException>().having((e) => e.message, 'message', allOf(parts.map(contains).toList())));

    test('directories that are not the root of a Flutter project', () async {
      final runner = FakeRunner();
      final error = failsWith(['create project']);
      await expectLater(init(runner, directory: temp), error);
      await expectLater(init(runner, directory: Directory(p.join(project.path, 'lib'))), error);
      write('pubspec.yaml', 'name: shop\ndependencies:\n  path: ^1.9.0\n');
      final before = snapshot();
      await expectLater(init(runner), error);
      expect(snapshot(), before);
      expect(runner.commands, isEmpty);
    });

    test('projects that allow a Dart version without null-aware elements', () async {
      for (final sdk in ["'>=3.0.0 <4.0.0'", '^3.7.2', 'any']) {
        write('pubspec.yaml', counterPubspec.replaceAll('sdk: ^3.11.0', 'sdk: $sdk'));
        final before = snapshot();
        await expectLater(init(FakeRunner()), failsWith(['3.8']), reason: sdk);
        expect(snapshot(), before);
      }
    });

    test('projects using another state management package', () async {
      for (final (type, package, suggestion) in [
        (ProjectType.bloc, 'get', '-t getx'),
        (ProjectType.getx, 'flutter_riverpod', '-t riverpod'),
        (ProjectType.riverpod, 'flutter_bloc', '-t bloc'),
      ]) {
        write('pubspec.yaml',
            counterPubspec.replaceFirst('  cupertino_icons', '  $package: any\n  cupertino_icons'));
        final before = snapshot();
        await expectLater(init(FakeRunner(), type: type), failsWith([package, suggestion]));
        expect(snapshot(), before);
      }
    });

    test('a missing Flutter command, before writing anything', () async {
      flutter = p.join(temp.path, 'no such', 'flutter');
      final before = snapshot();
      expect(await init(FakeRunner()), isFalse);
      expect(snapshot(), before);
    });
  });

  test('--no-pub writes the files but runs nothing', () async {
    final runner = FakeRunner();
    expect(await init(runner, pub: false), isTrue);
    expect(runner.commands, isEmpty);
    expect(file('lib/app/di.dart').existsSync(), isTrue);
  });

  test('a failing step stops and returns false', () async {
    final runner = FakeRunner(failOn: 'gen-l10n');
    expect(await init(runner), isFalse);
    expect(runner.commands, ['$flutter pub get', '$flutter gen-l10n']);
    expect(file('.fvmrc').existsSync(), isFalse);
  });

  test('an existing fvm configuration is left alone', () async {
    write('.fvm/fvm_config.json', '{"flutterSdkVersion": "3.32.0"}');
    await init(FakeRunner());
    expect(file('.fvmrc').existsSync(), isFalse);

    write('.fvmrc', '{"flutter": "3.32.0"}');
    await init(FakeRunner());
    expect(read('.fvmrc'), '{"flutter": "3.32.0"}');
  });
}
