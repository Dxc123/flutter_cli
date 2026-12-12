import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_create_project/create_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/template_bundle.dart';
import 'package:cli/cli_create_project/template_renderer.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:cli/cli_create_target.dart';
import 'package:cli/utils/cli_select.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// 记录命令的假 runner；`flutter create` 时模拟生成最小工程。
class FakeRunner implements CommandRunner {
  FakeRunner({this.failOn, this.version = '3.41.6', this.versionOutput});

  /// 参数中包含该值的命令返回失败
  final String? failOn;
  final String? version;

  /// 直接作为 `flutter --version --machine` 的输出（优先于 [version]）
  final String? versionOutput;
  final commands = <String>[];

  @override
  Future<int> run(String executable, List<String> arguments, {String? workingDirectory}) async {
    commands.add([executable, ...arguments].join(' '));
    if (failOn != null && arguments.contains(failOn)) return 1;
    if (arguments.first == 'create') {
      final dir = p.join(workingDirectory!, arguments.last);
      File(p.join(dir, 'pubspec.yaml'))
        ..createSync(recursive: true)
        ..writeAsStringSync('name: ${arguments.last}\n'
            'dependencies:\n  flutter:\n    sdk: flutter\n'
            'dev_dependencies:\n  flutter_test:\n    sdk: flutter\n'
            'flutter:\n  uses-material-design: true\n');
      File(p.join(dir, '.gitignore')).writeAsStringSync('build/\n');
      File(p.join(dir, 'lib/main.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('// counter app');
    }
    return 0;
  }

  @override
  Future<String?> capture(String executable, List<String> arguments,
          {String? workingDirectory}) async =>
      versionOutput ??
      (version == null ? null : 'Waiting...\n${jsonEncode({'frameworkVersion': version})}');
}

String? noExecutables(String name) => null;

void main() {
  final repoRoot = Directory.current.path;

  group('resolveCreateTarget project', () {
    test('accepts project:<name> and --project', () {
      expect(resolveCreateTarget(rest: ['project:my_app']).projectName, 'my_app');
      expect(resolveCreateTarget(project: 'shop').isProject, isTrue);
    });

    test('rejects conflicts, invalid and reserved names', () {
      for (final call in [
        () => resolveCreateTarget(project: 'a', page: 'b'),
        () => resolveCreateTarget(project: 'a', common: true),
        () => resolveCreateTarget(rest: ['project:My-App']),
        () => resolveCreateTarget(rest: ['project:']),
        () => resolveCreateTarget(project: '../evil'),
        () => resolveCreateTarget(project: 'class'),
        () => resolveCreateTarget(project: 'flutter'),
        () => resolveCreateTarget(project: 'dio'),
        () => resolveCreateTarget(project: 'go_router'),
        () => resolveCreateTarget(project: 'isar_community'),
      ]) {
        expect(call, throwsFormatException);
      }
    });
  });

  group('renderTemplate', () {
    const source = 'a\n// #db-begin\ndb\n// #db-end\n'
        '  // #nodb-begin\nnodb\n  // #nodb-end\n<!-- #db-begin -->\nmd\n<!-- #db-end -->\napp_template';

    test('keeps db blocks and replaces the package name', () {
      expect(renderTemplate(source, projectName: 'shop', db: true), 'a\ndb\nmd\nshop');
    });

    test('keeps nodb blocks without db', () {
      expect(renderTemplate(source, projectName: 'shop', db: false), 'a\nnodb\nshop');
    });

    test('db-only files are skipped without db', () {
      const file = '// #db-only\nimport x;';
      expect(renderTemplate(file, projectName: 'x', db: false), isNull);
      expect(renderTemplate(file, projectName: 'x', db: true), 'import x;');
    });

    test('handles CRLF line endings', () {
      final crlf = source.replaceAll('\n', '\r\n');
      expect(renderTemplate(crlf, projectName: 'shop', db: false), 'a\nnodb\nshop');
      expect(renderTemplate('// #db-only\r\nimport x;', projectName: 'x', db: false), isNull);
    });

    test('rejects nested or unbalanced markers', () {
      for (final bad in [
        '// #db-begin\n// #nodb-begin\n// #nodb-end\n// #db-end',
        '// #db-begin\nx',
        '// #db-end',
      ]) {
        expect(() => renderTemplate(bad, projectName: 'x', db: true), throwsFormatException);
      }
    });
  });

  group('bundled templates', () {
    test('templates.g.dart is up to date with templates/', () {
      final sources = readTemplateSources(Directory(p.join(repoRoot, templatesSourceDir)));
      final bundled = File(p.join(repoRoot, bundledTemplatesPath)).readAsStringSync();
      expect(bundleTemplates(sources), bundled,
          reason: '修改 templates/ 后请执行 dart run tool/bundle_templates.dart');
    });

    test('readTemplateSources normalises CRLF and rejects binary files', () {
      final root = Directory.systemTemp.createTempSync('cli_templates_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'getx', 'a.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('x\r\ny');
      expect(readTemplateSources(root)['getx'], {'a.txt': 'x\ny'});

      File(p.join(root.path, '_common', 'logo.png'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([0x89, 0x50, 0x4e, 0x47, 0xff, 0xfe]);
      expect(() => readTemplateSources(root), throwsFormatException);
    });

    test('every project type has a template', () {
      expect(projectTemplates.keys.toSet(), ProjectType.values.map((t) => t.name).toSet());
    });

    for (final type in ProjectType.values) {
      for (final db in [true, false]) {
        test('${type.name} renders cleanly (db: $db)', () {
          final files = renderTemplates(projectTemplates[type.name]!, projectName: 'shop', db: db);
          expect(
              files.keys,
              containsAll([
                'lib/main.dart',
                'README.md',
                'AGENTS.md',
                'analysis_options.yaml',
                'build.yaml',
                'test/widget_test.dart'
              ]));
          for (final MapEntry(key: path, value: content) in files.entries) {
            expect(content, isNot(contains(templatePackageName)), reason: path);
            expect(content, isNot(matches(RegExp(r'#(no)?db-(begin|end|only)'))), reason: path);
          }
          if (type.usesGenL10n) expect(files.keys, contains('l10n.yaml'));

          final dbFiles = files.keys.where((f) => f.contains('database')).toList();
          if (db && type.supportsDatabase) {
            expect(dbFiles, isNotEmpty);
          } else {
            expect(dbFiles, isEmpty);
            for (final MapEntry(key: path, value: content) in files.entries) {
              expect(content.toLowerCase(), isNot(contains('isar')), reason: path);
            }
          }
        });
      }
    }
  });

  group('projectDependencies', () {
    test('Isar only when db is enabled and supported', () {
      expect(projectDependencies(ProjectType.getx, db: true), contains('isar_community'));
      expect(
          projectDevDependencies(ProjectType.getx, db: true), contains('isar_community_generator'));
      expect(projectDependencies(ProjectType.getx, db: false), isNot(contains('isar_community')));
      expect(projectDependencies(ProjectType.riverpod, db: true), contains('isar_plus'));
      expect(projectDependencies(ProjectType.riverpod, db: false), isNot(contains('isar_plus')));
      expect(projectDependencies(ProjectType.bloc, db: true), isNot(contains('isar_plus')));
      expect(projectDependencies(ProjectType.bloc, db: true), contains('hive_ce'));
    });

    test('pins state management versions required by the specs', () {
      expect(projectDependencies(ProjectType.getx, db: false)['get'], '^4.7.3');
      expect(projectDependencies(ProjectType.riverpod, db: false)['flutter_riverpod'], '^2.6.1');
    });
  });

  group('resolveFlutterCommand', () {
    test('--flutter with several words derives the dart command', () {
      final cmd = resolveFlutterCommand('fvm flutter', which: noExecutables)!;
      expect(cmd.flutter, ['fvm', 'flutter']);
      expect(cmd.dart, ['fvm', 'dart']);
    });

    test('prefers fvm, then flutter on PATH, otherwise null', () {
      expect(resolveFlutterCommand(null, which: (n) => n == 'fvm' ? '/bin/fvm' : null)!.flutter,
          ['fvm', 'flutter']);
      expect(
          resolveFlutterCommand(null, which: (n) => n == 'flutter' ? '/sdk/flutter' : null)!
              .flutter,
          ['/sdk/flutter']);
      expect(resolveFlutterCommand(null, which: noExecutables), isNull);
    });

    group('with a fake SDK', () {
      late Directory temp;
      late String flutter;
      late String dart;
      setUp(() {
        temp = Directory.systemTemp.createTempSync('cli_sdk_');
        final bin = p.join(temp.path, 'My SDKs', 'flutter', 'bin');
        flutter = p.join(bin, 'flutter');
        dart = p.join(bin, Platform.isWindows ? 'dart.bat' : 'dart');
        for (final f in [flutter, dart]) {
          File(f)
            ..createSync(recursive: true)
            ..writeAsStringSync('');
        }
      });
      tearDown(() => temp.deleteSync(recursive: true));

      test('--flutter path containing spaces is one executable', () {
        final cmd = resolveFlutterCommand(flutter, which: noExecutables)!;
        expect(cmd.flutter, [flutter]);
        expect(cmd.dart, [dart]);
      });

      test('--flutter expands ~', () {
        final cmd = resolveFlutterCommand('~/My SDKs/flutter/bin/flutter',
            which: noExecutables, environment: {'HOME': temp.path})!;
        expect(cmd.flutter, [flutter]);
      });

      test('dart comes from the same SDK as flutter on PATH', () {
        final link = Link(p.join(temp.path, 'brew', 'flutter'))
          ..createSync(flutter, recursive: true);
        final cmd = resolveFlutterCommand(null,
            which: (n) =>
                switch (n) { 'flutter' => link.path, 'dart' => '/opt/other/dart', _ => null })!;
        expect(cmd.flutter, [link.path]);
        expect(cmd.dart, [File(dart).resolveSymbolicLinksSync()]);
      }, skip: Platform.isWindows ? 'symlinks need privileges on Windows' : null);

      test('--flutter path that does not exist is not split into a command', () {
        expect(resolveFlutterCommand(p.join(temp.path, 'No Such', 'flutter'), which: noExecutables),
            isNull);
      });

      test('--flutter command name uses the dart next to it on PATH', () {
        final cmd =
            resolveFlutterCommand('flutter', which: (n) => n == 'flutter' ? flutter : null)!;
        expect(cmd.flutter, ['flutter']);
        expect(cmd.dart, [dart]);
      });
    });
  });

  group('selectProjectType', () {
    test('returns the chosen type', () {
      expect(selectProjectType(select: (_, __) => 1), ProjectType.bloc);
    });

    test('asks for --type when there is no input', () {
      expect(
        () => selectProjectType(select: (title, _) => throw InputRequired(title)),
        throwsA(isA<InputRequired>().having((e) => e.message, 'message', contains('--type'))),
      );
    });
  });

  group('createProject', () {
    late Directory temp;
    late String flutter; // 位于 fvm 缓存目录结构中的假 flutter

    String fakeFile(String path) {
      File(path)
        ..createSync(recursive: true)
        ..writeAsStringSync('');
      return path;
    }

    setUp(() {
      temp = Directory.systemTemp.createTempSync('create_project_test_');
      flutter = fakeFile(p.join(temp.path, 'fvm', 'versions', '3.41.6', 'bin', 'flutter'));
    });
    tearDown(() => temp.deleteSync(recursive: true));

    Future<bool> create(ProjectOptions options, FakeRunner runner) => createProject(options,
        runner: runner, workingDirectory: temp.path, which: noExecutables, environment: const {});

    test('creates the project, writes templates and runs codegen in order', () async {
      final runner = FakeRunner();
      final ok = await create(
          ProjectOptions(name: 'shop', type: ProjectType.riverpod, flutter: flutter), runner);

      expect(ok, isTrue);
      expect(runner.commands, [
        '$flutter create --org com.example --project-name shop --platforms android,ios shop',
        '$flutter pub get',
        '$flutter gen-l10n',
        'dart run build_runner build',
      ]);
      final dir = p.join(temp.path, 'shop');
      expect(File(p.join(dir, 'lib/main.dart')).readAsStringSync(), contains('bootstrap()'));
      expect(File(p.join(dir, 'lib/core/database/isar_provider.dart')).existsSync(), isTrue);

      final pubspec = loadYaml(File(p.join(dir, 'pubspec.yaml')).readAsStringSync()) as YamlMap;
      expect(pubspec['dependencies']['flutter_riverpod'], '^2.6.1');
      expect(pubspec['dependencies']['isar_plus'], isNotNull);
      expect(pubspec['dependencies']['flutter_localizations']['sdk'], 'flutter');
      expect(pubspec['dev_dependencies']['build_runner'], isNotNull);
      expect(pubspec['flutter']['generate'], isTrue);
      expect(pubspec['flutter']['assets'], contains('assets/images/'));

      expect(File(p.join(dir, '.gitignore')).readAsStringSync(), contains('.env.*'));
      expect(jsonDecode(File(p.join(dir, '.fvmrc')).readAsStringSync()), {'flutter': '3.41.6'});
    });

    test('--no-pub and --no-db skip codegen and database files', () async {
      final runner = FakeRunner(version: null);
      final ok = await create(
          ProjectOptions(
              name: 'shop', type: ProjectType.getx, flutter: flutter, db: false, pub: false),
          runner);

      expect(ok, isTrue);
      expect(runner.commands, hasLength(1));
      final dir = p.join(temp.path, 'shop');
      expect(File(p.join(dir, 'lib/core/database/database_service.dart')).existsSync(), isFalse);
      expect(File(p.join(dir, 'pubspec.yaml')).readAsStringSync(), isNot(contains('isar')));
      // flutter 位于 fvm 的 versions/3.41.6 下：即使拿不到版本输出也能确定 fvm 版本名
      expect(jsonDecode(File(p.join(dir, '.fvmrc')).readAsStringSync()), {'flutter': '3.41.6'});
    });

    test('refuses a non-empty target directory without running anything', () async {
      File(p.join(temp.path, 'shop', 'keep.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('mine');
      final runner = FakeRunner();

      final ok = await create(
          ProjectOptions(name: 'shop', type: ProjectType.bloc, flutter: flutter), runner);

      expect(ok, isFalse);
      expect(runner.commands, isEmpty);
      expect(File(p.join(temp.path, 'shop', 'keep.txt')).readAsStringSync(), 'mine');
    });

    test('fails when no flutter command can be found', () async {
      final runner = FakeRunner();
      final ok = await create(ProjectOptions(name: 'shop', type: ProjectType.bloc), runner);
      expect(ok, isFalse);
      expect(runner.commands, isEmpty);
    });

    test('stops at the first failing step', () async {
      final runner = FakeRunner(failOn: 'get');
      final ok = await create(
          ProjectOptions(name: 'shop', type: ProjectType.bloc, flutter: flutter), runner);

      expect(ok, isFalse);
      expect(runner.commands.last, '$flutter pub get');
      expect(File(p.join(temp.path, 'shop', 'lib/app/di.dart')).existsSync(), isTrue);
      // .fvmrc 最后写入，失败时不会让后续 fvm 命令被未安装的版本卡住
      expect(File(p.join(temp.path, 'shop', '.fvmrc')).existsSync(), isFalse);
    });

    test('skips .fvmrc when the Flutter SDK is not managed by fvm', () async {
      final sdk = fakeFile(p.join(temp.path, 'sdk', 'bin', 'flutter'));
      final ok = await create(
          ProjectOptions(name: 'shop', type: ProjectType.bloc, flutter: sdk), FakeRunner());
      expect(ok, isTrue);
      expect(File(p.join(temp.path, 'shop', '.fvmrc')).existsSync(), isFalse);
    });

    test('fails clearly when --flutter points to a missing path', () async {
      final runner = FakeRunner();
      final ok = await create(
          ProjectOptions(
              name: 'shop',
              type: ProjectType.bloc,
              flutter: p.join(temp.path, 'no such', 'flutter')),
          runner);
      expect(ok, isFalse);
      expect(runner.commands, isEmpty);
    });

    test('tolerates unexpected version output', () async {
      for (final output in ['noise {"oops"', '[1, 2]', '{"frameworkVersion": 3}']) {
        final dir = Directory(p.join(temp.path, 'shop'));
        if (dir.existsSync()) dir.deleteSync(recursive: true);
        final ok = await create(
            ProjectOptions(name: 'shop', type: ProjectType.bloc, flutter: flutter, pub: false),
            FakeRunner(versionOutput: output));
        expect(ok, isTrue, reason: output);
      }
    });
  });

  group('projectDirectoryError', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('cli_dir_'));
    tearDown(() => temp.deleteSync(recursive: true));

    test('allows a missing or empty directory and refuses a non-empty one', () {
      expect(projectDirectoryError('shop', workingDirectory: temp.path), isNull);
      Directory(p.join(temp.path, 'shop')).createSync();
      expect(projectDirectoryError('shop', workingDirectory: temp.path), isNull);
      File(p.join(temp.path, 'shop', 'a.txt')).writeAsStringSync('x');
      expect(projectDirectoryError('shop', workingDirectory: temp.path), contains('不为空'));
      File(p.join(temp.path, 'file')).writeAsStringSync('x');
      expect(projectDirectoryError('file', workingDirectory: temp.path), isNotNull);
    });
  });

  group('fvmVersionFor', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('cli_fvm_'));
    tearDown(() => temp.deleteSync(recursive: true));

    const fvm = FlutterCommand(['fvm', 'flutter'], ['fvm', 'dart']);

    test('fvm command: only a released version installed in the fvm cache', () {
      final env = {'FVM_CACHE_PATH': temp.path};
      expect(fvmVersionFor(fvm, '3.41.6', environment: env), isNull);
      Directory(p.join(temp.path, 'versions', '3.41.6')).createSync(recursive: true);
      expect(fvmVersionFor(fvm, '3.41.6', environment: env), '3.41.6');
      expect(fvmVersionFor(fvm, '3.42.0-0.1.pre', environment: env), isNull);
      expect(fvmVersionFor(fvm, null, environment: env), isNull);
    });

    test('SDK path inside fvm versions uses the directory name', () {
      final inFvm = p.join(temp.path, 'fvm', 'versions', 'stable', 'bin', 'flutter');
      final plain = p.join(temp.path, 'sdk', 'bin', 'flutter');
      for (final f in [inFvm, plain]) {
        File(f).createSync(recursive: true);
      }
      expect(fvmVersionFor(FlutterCommand([inFvm], ['dart']), '3.41.6', environment: const {}),
          'stable');
      expect(fvmVersionFor(FlutterCommand([plain], ['dart']), '3.41.6', environment: const {}),
          isNull);
    });
  });
}
