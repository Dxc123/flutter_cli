import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_codegen/generate_locales.dart';
import 'package:cli/cli_codegen/packages.dart';
import 'package:cli/cli_codegen/sort_imports.dart';
import 'package:cli/cli_create_project/create_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// generate locales、install / remove、sort。
void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('bloc_tools_test_'));
  tearDown(() => temp.deleteSync(recursive: true));

  File file(String path) => File(p.join(temp.path, path));
  String read(String path) => file(path).readAsStringSync();
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  Matcher throwsCli(String text) =>
      throwsA(isA<CliException>().having((e) => e.message, 'message', contains(text)));
  bool noConfirm(String message) => fail('should not ask: $message');

  group('generate locales', () {
    late FlutterProject project;

    setUp(() {
      write('pubspec.yaml', 'name: shop\ndependencies:\n  flutter_bloc: any\n');
      project = FlutterProject.require(temp, {ProjectType.bloc});
    });

    void json(String name, Object content) => write('assets/locales/$name', jsonEncode(content));
    void arb(String locale, Map<String, Object> content) =>
        write('lib/l10n/app_$locale.arb', jsonEncode({'@@locale': locale, ...content}));
    Map<String, dynamic> readArb(String locale) =>
        jsonDecode(read('lib/l10n/app_$locale.arb')) as Map<String, dynamic>;
    bool hasArb(String locale) => file('lib/l10n/app_$locale.arb').existsSync();
    Set<String> arbFiles() =>
        {for (final f in Directory(file('lib/l10n').path).listSync()) p.basename(f.path)};
    Future<bool> run({
      List<String> args = const ['locales'],
      bool Function(String)? confirm,
      Future<bool> Function()? runGenL10n,
    }) =>
        runGenerateLocales(project, CommandArgs.parse(args),
            confirm: confirm ?? noConfirm, runGenL10n: runGenL10n);

    test('appends flattened keys to existing ARB files without asking', () async {
      write(
          'lib/l10n/app_en.arb',
          '{\n  "@@locale": "en",\n  "hello": "Hi {name}",\n  "@hello": {\n'
              '    "placeholders": {\n      "name": {}\n    }\n  },\n  "appTitle": "Shop"\n}\n');
      json('en.json', {
        'appTitle': 'Shop',
        'buttons': {
          'sign_in': 'Sign in',
          'SIGN_OUT': '登出 "x"',
          'retry': {'max-count': 3, 'enabled': true},
        },
        'error': {'404': 'Not found'},
      });
      expect(await run(), isTrue);
      expect(
          read('lib/l10n/app_en.arb'),
          '{\n  "@@locale": "en",\n  "hello": "Hi {name}",\n  "@hello": {\n'
          '    "placeholders": {\n      "name": {}\n    }\n  },\n  "appTitle": "Shop",\n'
          '  "buttonsSignIn": "Sign in",\n  "buttonsSignOut": "登出 \\"x\\"",\n'
          '  "buttonsRetryMaxCount": "3",\n  "buttonsRetryEnabled": "true",\n'
          '  "error404": "Not found"\n}\n');
    });

    test('leaves an ARB file that already has everything untouched', () async {
      const compact = '{"@@locale":"en","a":"A"}';
      write('lib/l10n/app_en.arb', compact);
      json('en.json', {'a': 'A'});
      expect(await run(), isTrue);
      expect(read('lib/l10n/app_en.arb'), compact);
    });

    test('asks once before changing existing values and writes nothing when refused', () async {
      arb('en', {'a': 'A', 'b': 'B'});
      arb('zh', {'a': '甲'});
      json('en.json', {'a': 'A2', 'c': 'C'});
      json('zh.json', {'a': '乙', 'c': '丙'});
      final asked = <String>[];
      var generated = 0;
      Future<bool> answer(bool yes) => run(
            confirm: (m) {
              asked.add(m);
              return yes;
            },
            runGenL10n: () async => ++generated > 0,
          );
      expect(await answer(false), isTrue);
      expect(readArb('en'), {'@@locale': 'en', 'a': 'A', 'b': 'B'});
      expect((asked.length, generated), (1, 0));

      expect(await answer(true), isTrue);
      expect(readArb('en'), {'@@locale': 'en', 'a': 'A2', 'b': 'B', 'c': 'C'});
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '乙', 'c': '丙'});
      expect((asked.length, generated), (2, 1));
    });

    test('a single variant is merged into the language ARB', () async {
      arb('en', {'a': 'A'});
      json('en_US.json', {'b': 'B'});
      json('zh-CN.json', {'a': '甲', 'b': '乙'});
      expect(await run(), isTrue);
      expect(readArb('en'), {'@@locale': 'en', 'a': 'A', 'b': 'B'});
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '甲', 'b': '乙'});
      expect(hasArb('en_US') || hasArb('zh_CN'), isFalse);
    });

    test('several variants share one base ARB, the rest get their own', () async {
      json('en.json', {'a': 'A'});
      json('en-GB.json', {'a': 'A gb'});
      json('zh_Hant_TW.json', {'a': '台'});
      json('zh_Hans.json', {'a': '简'});
      json('zh_Hant.json', {'a': '繁'});
      expect(await run(), isTrue);
      expect(readArb('en'), {'@@locale': 'en', 'a': 'A'});
      expect(readArb('en_GB'), {'@@locale': 'en_GB', 'a': 'A gb'});
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '简'});
      expect(readArb('zh_Hant'), {'@@locale': 'zh_Hant', 'a': '繁'});
      expect(readArb('zh_Hant_TW'), {'@@locale': 'zh_Hant_TW', 'a': '台'});
      expect(hasArb('zh_Hans'), isFalse);
    });

    test('a regional variant never lands in an existing base ARB', () async {
      arb('en', {'a': 'A'});
      arb('zh', {'a': '简'});
      json('zh_TW.json', {'b': '繁'});
      json('en_GB.json', {'a': 'A gb'});
      json('en_US.json', {'c': 'C'});
      expect(await run(), isTrue);
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '简'});
      expect(readArb('zh_TW'), {'@@locale': 'zh_TW', 'b': '繁'});
      expect(readArb('en'), {'@@locale': 'en', 'a': 'A', 'c': 'C'});
      expect(readArb('en_GB'), {'@@locale': 'en_GB', 'a': 'A gb'});
    });

    test('running again writes to the same files', () async {
      json('en_GB.json', {'a': 'A gb'}); // 语言还没有 ARB：两个都写，gen-l10n 要求有 app_en.arb
      json('km_KH.json', {'a': 'ក'}); // 通常只有一个地区
      json('ar_EG.json', {'a': 'eg'});
      json('ar_SA.json', {'a': 'sa'});
      json('zh_CN.json', {'a': '简'});
      expect(await run(), isTrue);
      final files = arbFiles();
      expect(files, {
        for (final locale in ['en', 'en_GB', 'km', 'ar', 'ar_SA', 'zh']) 'app_$locale.arb',
      });
      expect((readArb('ar')['a'], readArb('ar_SA')['a']), ('eg', 'sa'));

      json('en_GB.json', {'a': 'A gb', 'b': 'B gb'});
      json('km_KH.json', {'a': 'ក', 'b': 'ខ'});
      expect(await run(), isTrue);
      expect(arbFiles(), files);
      expect(readArb('km'), {'@@locale': 'km', '@@x-source': 'km_KH', 'a': 'ក', 'b': 'ខ'});
      expect((readArb('en')['b'], readArb('en_GB')['b']), ('B gb', 'B gb'));
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '简'});

      // 之后增加的地区不会改变已有的对应关系
      json('ar_AE.json', {'a': 'ae'});
      expect(await run(), isTrue);
      expect((readArb('ar')['a'], readArb('ar_AE')['a']), ('eg', 'ae'));

      // 有了 en_US，app_en.arb 改由它更新
      json('en_US.json', {'a': 'A us'});
      json('en_GB.json', {'a': 'A gb', 'b': 'B gb2'});
      expect(await run(confirm: (_) => true), isTrue);
      expect((readArb('en')['a'], readArb('en')['b']), ('A us', 'B gb'));
      expect(readArb('en_GB')['b'], 'B gb2');
      expect(hasArb('en_US'), isFalse);
    });

    test('a template ARB with a region is written along with its language', () async {
      write('l10n.yaml', 'template-arb-file: app_en_US.arb\n');
      json('en_US.json', {'a': 'A'});
      json('zh_CN.json', {'a': '甲'});
      expect(await run(), isTrue);
      expect(arbFiles(), {'app_en.arb', 'app_en_US.arb', 'app_zh.arb'});
      json('en_US.json', {'a': 'A', 'b': 'B'});
      expect(await run(), isTrue);
      expect((readArb('en')['b'], readArb('en_US')['b']), ('B', 'B'));
    });

    test('changing a value only replaces that value', () async {
      const before = '{\n    "@@locale": "en",\n\n    "ok": "OK\\u00a0now",   "a" : "old \\"x\\"",\n'
          '    "@a": {"description": "a", "x-list": ["a", {"a": "keep"}]},\n    "n": 3\n}\n';
      write('lib/l10n/app_en.arb', before);
      json('en.json', {'a': 'new "y"', 'n': 4, 'z': 'Z'});
      expect(await run(confirm: (_) => true), isTrue);
      expect(
          read('lib/l10n/app_en.arb'),
          before
              .replaceFirst(r'"old \"x\""', r'"new \"y\""')
              .replaceFirst('"n": 3\n', '"n": "4",\n    "z": "Z"\n'));
    });

    test('adding keys keeps the format of the existing ARB', () async {
      const before = '{\n    "@@locale": "en",\n\n    "ok": "OK\\u00a0now",\n'
          '    "@ok": {"description": "x"}';
      write('lib/l10n/app_en.arb', '$before\n}\n');
      write('lib/l10n/app_zh.arb', '{}');
      json('en.json', {'b': 'B'});
      json('zh.json', {'b': '乙'});
      expect(await run(), isTrue);
      expect(read('lib/l10n/app_en.arb'), '$before,\n    "b": "B"\n}\n');
      expect(read('lib/l10n/app_zh.arb'), '{\n  "b": "乙"\n}');
    });

    test('a variant that already has its own ARB is merged into it', () async {
      arb('en', {'a': 'A'});
      arb('zh', {'a': '简'});
      arb('zh_TW', {});
      json('zh_TW.json', {'a': '繁'});
      expect(await run(), isTrue);
      expect(readArb('zh'), {'@@locale': 'zh', 'a': '简'});
      expect(readArb('zh_TW'), {'@@locale': 'zh_TW', 'a': '繁'});
    });

    test('reads arb-dir and the file prefix from l10n.yaml, and an explicit directory', () async {
      write('l10n.yaml', 'arb-dir: lib/i18n/\ntemplate-arb-file: my_intl_zh.arb\n');
      write('i18n/zh.json', '{"a": "甲"}');
      expect(await run(args: ['locales', 'i18n']), isTrue);
      expect(jsonDecode(read('lib/i18n/my_intl_zh.arb')), {'@@locale': 'zh', 'a': '甲'});
      write('other/zh.json', '{"b": "乙"}');
      expect(await run(args: ['locales', file('other').path]), isTrue);
      expect(jsonDecode(read('lib/i18n/my_intl_zh.arb')), {'@@locale': 'zh', 'a': '甲', 'b': '乙'});
    });

    test('warns about keys missing from the template ARB', () async {
      arb('en', {'a': 'A'});
      json('zh.json', {'a': '甲', 'only_zh': '乙'});
      await expectLater(
          () => run(), prints(allOf(contains('zh.json'), contains('onlyZh'), contains('忽略'))));
      expect(readArb('zh')['onlyZh'], '乙');
    });

    test('rejects invalid keys and values, naming the file and key', () async {
      for (final (content, key) in [
        ({'class': 'x'}, 'class'),
        ({'404': 'x'}, '404'),
        ({'delegate': 'x'}, 'delegate'),
        ({'to_string': 'x'}, 'to_string'),
        ({'intl': 'x'}, 'intl'),
        ({'num': 'x'}, 'num'),
        ({'override': 'x'}, 'override'),
        ({'dynamic': 'x'}, 'dynamic'),
        ({'按钮': 'x'}, '按钮'),
        ({'@@locale': 'en'}, '@@locale'),
        (
          {
            'a': {'b': []}
          },
          'a.b'
        ),
        ({'a': null}, 'a'),
        ({'sign_in': 'x', 'signIn': 'y'}, 'signIn'),
        (
          {
            'a_b': 'x',
            'a': {'b': 'y'}
          },
          'a.b'
        ),
      ]) {
        json('en.json', content);
        await expectLater(run, throwsCli('en.json 的键 "$key"'), reason: '$content');
      }
      expect(hasArb('en'), isFalse);

      // 这些关键字可以作为 getter 名称
      const allowed = ['export', 'import', 'required', 'get', 'set', 'show', 'part', 'await', 'on'];
      json('en.json', {for (final key in allowed) key: 'x'});
      expect(await run(), isTrue);
      expect(readArb('en').keys, ['@@locale', ...allowed]);
    });

    test('rejects unusable input before writing anything', () async {
      await expectLater(run, throwsCli('目录不存在'));
      write('assets/locales/readme.md', '');
      await expectLater(run, throwsCli('没有'));
      json('strings.json', {'a': 'A'});
      await expectLater(run, throwsCli('strings.json'));
      file('assets/locales/strings.json').deleteSync();
      write('assets/locales/zh.json', '{"a": ');
      await expectLater(run, throwsCli('zh.json 不是有效的 JSON'));
      json('zh.json', ['a']);
      await expectLater(run, throwsCli('zh.json'));
      json('zh.json', {'a': '甲'});
      await expectLater(run, throwsCli('模板 ARB lib/l10n/app_en.arb 不存在'));
      json('en_US.json', {'a': 'A'});
      json('en-US.json', {'a': 'A'});
      await expectLater(run, throwsCli('同一种语言'));
      expect(Directory(p.join(temp.path, 'lib')).existsSync(), isFalse);
      for (final args in [
        ['locales', 'a', 'b'],
        ['locales', 'on', 'user'],
        ['locales:x'],
      ]) {
        await expectLater(() => run(args: args), throwsFormatException, reason: '$args');
      }
    });

    test('reports a failed gen-l10n', () async {
      json('en.json', {'a': 'A'});
      expect(await run(runGenL10n: () async => false), isFalse);
      expect(hasArb('en'), isTrue);
    });
  });

  group('packages', () {
    const command = FlutterCommand(['fvm', 'flutter'], ['fvm', 'dart']);
    late _FakeRunner runner;

    setUp(() {
      runner = _FakeRunner();
      write('pubspec.yaml', 'name: any_app\n');
    });

    Future<bool> install(List<String> packages, {bool dev = false, String? cwd}) =>
        installPackages(packages,
            dev: dev, command: command, runner: runner, workingDirectory: cwd ?? temp.path);
    Future<bool> remove(List<String> packages) => removePackages(packages,
        command: command, runner: runner, workingDirectory: temp.path);

    test('install adds everything with one pub add in the project root', () async {
      final sub = Directory(p.join(temp.path, 'lib', 'x'))..createSync(recursive: true);
      expect(await install(['dio', 'path:1.6.4', 'intl:^0.20.0', 'a:>=1.0.0 <2.0.0'], cwd: sub.path),
          isTrue);
      expect(runner.calls, ['fvm|flutter|pub|add|dio|path:1.6.4|intl:^0.20.0|a:>=1.0.0 <2.0.0']);
      expect(p.equals(runner.directories.single!, temp.path), isTrue);
    });

    test('dev dependencies and remove', () async {
      expect(await install(['bloc_test', 'mocktail:1.0.4'], dev: true), isTrue);
      expect(await remove(['dio', 'path']), isTrue);
      expect(runner.calls, [
        'fvm|flutter|pub|add|dev:bloc_test|dev:mocktail:1.0.4',
        'fvm|flutter|pub|remove|dio|path',
      ]);
    });

    test('rejects flags and invalid names or versions before running anything', () async {
      for (final package in ['--dev', '-C/tmp', 'Dio', '1a', 'a-b', '', 'dev:', 'a:{git: x}']) {
        await expectLater(install(['dio', package]), throwsFormatException, reason: package);
      }
      for (final package in ['--dry-run', 'dio:1.0.0', '']) {
        await expectLater(remove([package]), throwsFormatException, reason: package);
      }
      await expectLater(install([]), throwsFormatException);
      await expectLater(remove([]), throwsFormatException);
      expect(runner.calls, isEmpty);
    });

    test('returns false when pub fails, throws outside a project', () async {
      runner.exitCode = 65;
      expect(await install(['dio']), isFalse);
      expect(await remove(['dio']), isFalse);
      file('pubspec.yaml').deleteSync();
      await expectLater(() => install(['dio']), throwsCli('pubspec.yaml'));
    });
  });

  group('sortImports', () {
    String sort(String source) => sortImports(source, packageName: 'shop');

    /// 排序结果正确，且再次排序不变。
    void check(String source, String expected) {
      expect(sort(source), expected);
      expect(sort(expected), expected);
    }

    test('groups, sorts and removes duplicates, then exports', () {
      check(
          "export 'src/b.dart';\nimport 'b.dart';\nimport 'package:shop/z.dart';\n"
          "import 'package:dio/dio.dart';\nimport '../a.dart';\n\n\nimport 'dart:io';\n"
          "import 'package:shop/a.dart';\nimport 'package:dio/dio.dart';\n"
          "import 'package:bloc/bloc.dart';\nimport 'dart:async';\n"
          "export 'package:shop/c.dart';\n\nvoid main() {}\n",
          "import 'dart:async';\nimport 'dart:io';\n\n"
              "import 'package:bloc/bloc.dart';\nimport 'package:dio/dio.dart';\n\n"
              "import 'package:shop/a.dart';\nimport 'package:shop/z.dart';\n"
              "import '../a.dart';\nimport 'b.dart';\n\n"
              "export 'package:shop/c.dart';\nexport 'src/b.dart';\n\nvoid main() {}\n");
    });

    test('keeps multi-line, prefixed and conditional directives intact', () {
      check(
          "import 'z.dart'\n    if (dart.library.io) 'z_io.dart'\n"
          "    if (dart.library.js_interop == 'true') 'z_web.dart';\n"
          "import 'package:b/b.dart'\n    show\n        B, // keep ;\n        C;\n"
          "import 'package:a/a.dart' deferred as a;\nimport 'package:a/a.dart' as a2 hide X;\n"
          "\nfinal x = 1;",
          "import 'package:a/a.dart' deferred as a;\nimport 'package:a/a.dart' as a2 hide X;\n"
              "import 'package:b/b.dart'\n    show\n        B, // keep ;\n        C;\n\n"
              "import 'z.dart'\n    if (dart.library.io) 'z_io.dart'\n"
              "    if (dart.library.js_interop == 'true') 'z_web.dart';\n\nfinal x = 1;");
    });

    test('comments above and beside a directive move with it', () {
      check(
          "// Copyright\n\nimport 'b.dart'; // about b\n// ignore: unused_import\n"
          "import 'a.dart';\n// import 'old.dart';\n\nclass A {}\n",
          "// Copyright\n\n// ignore: unused_import\nimport 'a.dart';\n"
              "import 'b.dart'; // about b\n// import 'old.dart';\n\nclass A {}\n");
      check(
          "// Copyright\n\n// about b\n/* more */\nimport 'b.dart';\nimport 'a.dart' /* a */;\n",
          "// Copyright\n\nimport 'a.dart' /* a */;\n// about b\n/* more */\nimport 'b.dart';\n");
      check("import 'b.dart';\n/* nested /* comment */ */\nimport 'a.dart';\n",
          "/* nested /* comment */ */\nimport 'a.dart';\nimport 'b.dart';\n");
    });

    test('file header, library, parts and code stay in place', () {
      check(
          '#!/usr/bin/env dart\n// Copyright\n// ignore_for_file: x\n// ignore: unused_import\n'
          "import 'b.dart';\nimport 'a.dart';\n",
          '#!/usr/bin/env dart\n// Copyright\n// ignore_for_file: x\n'
              "import 'a.dart';\n// ignore: unused_import\nimport 'b.dart';\n");
      check(
          "// Copyright\n\n// @dart=3.0\nimport 'b.dart';\nimport 'a.dart';\n",
          "// Copyright\n\n// @dart=3.0\nimport 'a.dart';\nimport 'b.dart';\n");
      check(
          "/// Docs.\n@JS('x; import')\nlibrary shop.a; // lib\n\n// about b\nimport 'b.dart';\n"
          "import 'a.dart';\n\npart 'z.g.dart';\npart 'a.g.dart';\n\n@immutable\nclass  A {}\n",
          "/// Docs.\n@JS('x; import')\nlibrary shop.a; // lib\n\nimport 'a.dart';\n// about b\n"
              "import 'b.dart';\n\npart 'z.g.dart';\npart 'a.g.dart';\n\n@immutable\nclass  A {}\n");
    });

    test('keeps a commented duplicate instead of a bare one', () {
      check("import 'b.dart';\nimport 'a.dart';\nimport 'b.dart'; // why\n",
          "import 'a.dart';\nimport 'b.dart'; // why\n");
    });

    test('exports organised in comment sections are only sorted inside their section', () {
      check(
          "// 说明\n\n// user\nexport 'user/z.dart';\nexport 'user/a.dart';\n\n\n"
          "// auth\nexport 'auth/b.dart';\n// 其他\nexport 'x.dart';\nexport 'b.dart';\n",
          "// 说明\n\n// user\nexport 'user/a.dart';\nexport 'user/z.dart';\n\n"
              "// auth\nexport 'auth/b.dart';\n// 其他\nexport 'b.dart';\nexport 'x.dart';\n");
      // 文件头的注释不是分组说明
      check("// Shop\nexport 'src/b.dart';\nimport 'dart:async';\n\nexport 'src/a.dart';\n",
          "// Shop\nimport 'dart:async';\n\nexport 'src/a.dart';\nexport 'src/b.dart';\n");
      check("// user\nexport 'user/a.dart';\n// auth\nexport 'auth/b.dart';\n",
          "// user\nexport 'user/a.dart';\n// auth\nexport 'auth/b.dart';\n");
    });

    test('leaves files with anything unclear in the directives unchanged', () {
      for (final source in [
        "import 'b.dart';\n\n// section\n\nimport 'a.dart';\n",
        "import 'b.dart'; /* spans\nlines */\nimport 'a.dart';\n",
        "import 'b.dart';\n/* /* unclosed */\nimport 'a.dart';\n",
        "@TestOn('vm')\nimport 'b.dart';\nimport 'a.dart';\n",
        "import 'b.dart'\nimport 'a.dart';\n",
        "import 'b.dart'; // b\nimport 'a.dart'; void main() {}\n",
        "import 'b\$x.dart';\nimport 'a.dart';\n",
      ]) {
        expect(sort(source), source);
      }
    });

    test('ignores files without directives and import-like text in code', () {
      for (final source in [
        '',
        "part of 'b.dart';\n\nclass A {}\n",
        "import 'a.dart';\n\nconst s = '''\nimport 'z.dart';\nimport 'b.dart';\n''';\n",
      ]) {
        expect(sort(source), source);
      }
    });

    test('preserves CRLF', () {
      check("// h\r\n\r\nimport 'b.dart'; // b\r\nimport 'dart:io';\r\n\r\nvoid main() {}\r\n",
          "// h\r\n\r\nimport 'dart:io';\r\n\r\nimport 'b.dart'; // b\r\n\r\nvoid main() {}\r\n");
    });

    test('bundled Bloc template: idempotent, lib/ already sorted', () {
      final template = projectTemplates['bloc']!.entries.where((e) => e.key.endsWith('.dart'));
      expect(template, isNotEmpty);
      final changed = <String>[];
      for (final MapEntry(key: path, value: source) in template) {
        final sorted = sortImports(source, packageName: 'app_template');
        expect(sortImports(sorted, packageName: 'app_template'), sorted, reason: path);
        if (sorted != source) changed.add(path);
        // 只会合并本项目 package 导入与相对路径导入之间的空行
        expect(sorted.replaceAll('\n', ''), source.replaceAll('\n', ''), reason: path);
      }
      expect(changed.where((path) => path.startsWith('lib/')), isEmpty);
    });
  });

  group('sort command', () {
    const unsorted = "import 'b.dart';\nimport 'a.dart';\n";
    const sorted = "import 'a.dart';\nimport 'b.dart';\n";

    setUp(() => write('pubspec.yaml', 'name: shop\n'));

    test('"." sorts lib and skips generated, hidden and build files', () {
      const skipped = [
        'lib/a.g.dart',
        'lib/a.freezed.dart',
        'lib/a.mocks.dart',
        'lib/l10n/app_localizations.dart',
        'lib/l10n/app_localizations_en.dart',
        'lib/.hidden/a.dart',
        'build/a.dart',
        'test/a_test.dart',
      ];
      for (final path in [...skipped, 'lib/a.dart', 'lib/build/c.dart', 'lib/x/b.dart']) {
        write(path, unsorted);
      }
      write('lib/done.dart', sorted);
      final changed = sortImportFiles(['.'], cwd: temp);
      expect(changed.map((f) => p.posix.joinAll(p.split(p.relative(f.path, from: temp.path)))),
          ['lib/a.dart', 'lib/build/c.dart', 'lib/x/b.dart']);
      expect(read('lib/a.dart'), sorted);
      for (final path in skipped) {
        expect(read(path), unsorted, reason: path);
      }
      expect(sortImportFiles(['.'], cwd: temp), isEmpty);
    });

    test('accepts files and directories relative to cwd, and uses the project name', () {
      write('lib/a.dart', "import 'package:shop/a.dart';\nimport 'package:dio/dio.dart';\n");
      write('test/a_test.dart', unsorted);
      expect(
          () => runSortImports(['a.dart', '../test'], cwd: Directory(p.join(temp.path, 'lib'))),
          prints(contains('已整理 2 个文件')));
      expect(read('lib/a.dart'),
          "import 'package:dio/dio.dart';\n\nimport 'package:shop/a.dart';\n");
      expect(read('test/a_test.dart'), sorted);
    });

    test('finds every project before changing any file', () {
      write('a/pubspec.yaml', 'name: a\n');
      write('a/lib/a.dart', unsorted);
      file('pubspec.yaml').deleteSync();
      write('b/b.dart', unsorted);
      expect(() => sortImportFiles(['a', 'b'], cwd: temp), throwsCli('b.dart'));
      expect(read('a/lib/a.dart'), unsorted);
    });

    test('handles very long block comments', () {
      final rest = '\n/* ${'old code * / \n' * 20000} */\nvoid main() {}\n';
      write('lib/a.dart', '$unsorted$rest');
      sortImportFiles(['.'], cwd: temp);
      expect(read('lib/a.dart'), '$sorted$rest');
    });

    test('warns about files it does not understand', () {
      const source = "import 'b.dart';\n\n// section\n\nimport 'a.dart';\n";
      write('lib/a.dart', source);
      expect(() => runSortImports(['.'], cwd: temp),
          prints(allOf(contains('无法识别'), contains('没有需要整理的文件'))));
      expect(read('lib/a.dart'), source);
    });

    test('rejects missing paths and files that are not Dart', () {
      expect(() => runSortImports([], cwd: temp), throwsFormatException);
      expect(() => runSortImports(['nope'], cwd: temp), throwsCli('nope'));
      expect(() => runSortImports(['pubspec.yaml'], cwd: temp), throwsCli('不是 Dart 文件'));
    });
  });
}

class _FakeRunner implements CommandRunner {
  final calls = <String>[];
  final directories = <String?>[];
  int exitCode = 0;

  @override
  Future<int> run(String executable, List<String> arguments, {String? workingDirectory}) async {
    calls.add([executable, ...arguments].join('|'));
    directories.add(workingDirectory);
    return exitCode;
  }

  @override
  Future<String?> capture(String executable, List<String> arguments,
          {String? workingDirectory}) async =>
      null;
}
