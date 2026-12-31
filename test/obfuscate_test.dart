import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_obfuscate/obfuscate.dart';
import 'package:cli/cli_obfuscate/sensitive_words.dart';
import 'package:cli/cli_obfuscate/words_utils.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void write(String path, String content) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
}

Map<String, dynamic> readConfig() =>
    jsonDecode(File('lib/app_config.json').readAsStringSync());

void main() {
  late Directory temp;
  late Directory original;

  setUp(() {
    original = Directory.current;
    temp = Directory.systemTemp.createTempSync('obfuscate_test_');
    Directory.current = temp.path;
    write('pubspec.yaml', 'name: demo\n');
    write('lib/app/common/api/api.dart', '''
// '/commented/path'
const a = '/user/info';
const b = "/user/{id}/detail";
''');
    write('lib/model.dart', '''
import 'v_import_v.dart';
// v_comment_v
final partner = json['v_userName_v'];
final code = json['r_code_r'];
const other = '/user/info';
const web = '/not/an/api';
''');
  });

  tearDown(() {
    Directory.current = original.path;
    temp.deleteSync(recursive: true);
  });

  test('config maps only code in scope and keeps placeholders', () {
    generateObfuscateConfig();
    final config = readConfig();

    expect(config['packageGroup'], 'Demo');
    expect(config['pathMapping'].keys, ['/user/info', '/user/{id}/detail']);
    expect(config['pathMapping']['/user/{id}/detail'], endsWith('/{id}'));
    expect(config['propMapping'].keys, ['v_userName_v']);
    expect(config['rootMapping'].keys,
        containsAll(['r_code_r', 'r_data_r', 'r_message_r', 'r_success_r']));
  });

  test('config keeps existing mappings', () {
    write('lib/app_config.json',
        '{"packageGroup":"Keep","propMapping":{"v_userName_v":"fixedName"}}');
    generateObfuscateConfig();
    final config = readConfig();

    expect(config['packageGroup'], 'Keep');
    expect(config['propMapping']['v_userName_v'], 'fixedName');
    expect(config['pathMapping'], hasLength(2));
  });

  test('apply rewrites mapped tokens and is idempotent', () {
    generateObfuscateConfig();
    final config = readConfig();

    expect(applyObfuscation(), 2);
    final model = File('lib/model.dart').readAsStringSync();

    expect(model, contains("json['${config['propMapping']['v_userName_v']}']"));
    expect(model, contains("json['${config['rootMapping']['r_code_r']}']"));
    expect(model, contains("'${config['pathMapping']['/user/info']}'"));
    expect(model, contains("'/not/an/api'"));
    expect(model, contains('v_import_v'));
    expect(model, contains('v_comment_v'));
    expect(model, endsWith('\n'));
    expect(applyObfuscation(), 0);
  });

  test('ignores markers embedded in other identifiers', () {
    write('lib/icon.dart', '''
final icon = Icons.star_border_rounded;
final view = nav_bar_view;
final name = "\$v_userName_v";
''');
    generateObfuscateConfig();
    final config = readConfig();

    expect(config['rootMapping'].keys, isNot(contains('r_border_r')));
    expect(config['propMapping'].keys, isNot(contains('v_bar_v')));
    applyObfuscation();
    final icon = File('lib/icon.dart').readAsStringSync();
    expect(icon, contains('Icons.star_border_rounded'));
    expect(icon, contains('nav_bar_view'));
    expect(icon, contains('"\$${config['propMapping']['v_userName_v']}"'));
  });

  test('config after apply does not obfuscate paths again', () {
    generateObfuscateConfig();
    final before = readConfig();
    applyObfuscation();

    generateObfuscateConfig();

    expect(readConfig(), before);
    expect(applyObfuscation(), 0);
  });

  test('apply writes nothing on dry run or unmapped properties', () {
    generateObfuscateConfig();
    final before = File('lib/model.dart').readAsStringSync();

    expect(applyObfuscation(dryRun: true), 2);
    expect(File('lib/model.dart').readAsStringSync(), before);

    write('lib/zzz.dart', "final x = 'v_unknown_v';\n");
    expect(applyObfuscation, throwsA(isA<ObfuscateException>()));
    expect(File('lib/model.dart').readAsStringSync(), before);
  });

  test('reports missing config and api directory', () {
    expect(applyObfuscation, throwsA(isA<ObfuscateException>()));
    expect(() => generateObfuscateConfig(apiDir: 'nope'),
        throwsA(isA<ObfuscateException>()));
  });

  group('custom paths', () {
    Map<String, dynamic> read(String path) => jsonDecode(File(path).readAsStringSync());

    Map<String, String> snapshot() => {
          for (final f in temp.listSync(recursive: true).whereType<File>())
            p.relative(f.path, from: temp.path): f.readAsStringSync(),
        };

    Matcher fails(String message) => throwsA(
        isA<ObfuscateException>().having((e) => e.message, 'message', contains(message)));

    setUp(() {
      write('client/src/network/api.dart', "const a = '/shop/list';\n");
      write('client/src/model.dart', "const b = ['/shop/list', 'v_shopName_v'];\n");
    });

    test('source-dir, api-dir and config-file replace every default path', () {
      final libBefore = File('lib/model.dart').readAsStringSync();
      generateObfuscateConfig(
          sourceDir: 'client/src', apiDir: 'network', configFile: 'tool/conf/obfuscate.json');

      final config = read('tool/conf/obfuscate.json');
      expect(config['pathMapping'].keys, ['/shop/list']);
      expect(config['propMapping'].keys, ['v_shopName_v']);
      expect(File('lib/app_config.json').existsSync(), isFalse);
      expect(File('client/src/app_config.json').existsSync(), isFalse);

      int apply({bool dryRun = false}) => applyObfuscation(
          dryRun: dryRun, sourceDir: 'client/src', configFile: 'tool/conf/obfuscate.json');
      final before = snapshot();
      expect(apply(dryRun: true), 2);
      expect(snapshot(), before);
      expect(apply(), 2);
      expect(File('client/src/model.dart').readAsStringSync(),
          "const b = ['${config['pathMapping']['/shop/list']}', "
          "'${config['propMapping']['v_shopName_v']}'];\n");
      expect(File('lib/model.dart').readAsStringSync(), libBefore);
    });

    test('each option works on its own', () {
      generateObfuscateConfig(sourceDir: 'client/src', apiDir: 'network');
      expect(read('client/src/app_config.json')['pathMapping'].keys, ['/shop/list']);
      expect(applyObfuscation(sourceDir: 'client/src'), 2);

      generateObfuscateConfig(configFile: 'obfuscate.json');
      expect(read('obfuscate.json')['pathMapping'], hasLength(2));
      expect(applyObfuscation(configFile: 'obfuscate.json'), 2);
      expect(File('lib/app_config.json').existsSync(), isFalse);
    });

    test('relative paths start from the project root in a subdirectory', () {
      Directory.current = p.join(temp.path, 'client', 'src');
      generateObfuscateConfig(
          sourceDir: './client/src/', apiDir: 'network', configFile: 'out/a.json');
      Directory.current = temp.path;
      expect(read('out/a.json')['pathMapping'], hasLength(1));
    });

    test('absolute paths, spaces and Chinese names', () {
      write('源码 目录/接口 层/api.dart', "const a = '/shop/list';\n");
      final root = temp.path;
      generateObfuscateConfig(
          sourceDir: p.join(root, '源码 目录'),
          apiDir: p.join(root, '源码 目录', '接口 层'),
          configFile: p.join(root, '配置 文件', '混淆.json'));
      expect(read('配置 文件/混淆.json')['pathMapping'].keys, ['/shop/list']);
      expect(applyObfuscation(sourceDir: '源码 目录', configFile: '配置 文件/混淆.json'), 1);
    });

    test('an absolute api-dir may go through a symlink', () {
      Link('link').createSync(p.join(temp.path, 'client'));
      generateObfuscateConfig(
          sourceDir: 'client/src',
          apiDir: p.join(temp.path, 'link', 'src', 'network'),
          configFile: 'a.json');
      expect(read('a.json')['pathMapping'].keys, ['/shop/list']);
    }, skip: Platform.isWindows ? 'symlinks need extra permission on Windows' : null);

    test('backslashes are separators on every platform', () {
      generateObfuscateConfig(
          sourceDir: r'client\src', apiDir: r'.\network', configFile: r'tool\a.json');
      expect(read('tool/a.json')['pathMapping'], hasLength(1));

      expect(resolveObfuscatePath('/proj', r'a\b/c', context: p.posix), '/proj/a/b/c');
      expect(resolveObfuscatePath(r'C:\proj', r'a\b/c', context: p.windows), r'C:\proj\a\b\c');
      expect(resolveObfuscatePath(r'C:\proj', r'D:\x y\z', context: p.windows), r'D:\x y\z');
    });

    test('invalid paths are explained and nothing is written', () {
      final before = snapshot();
      expect(() => generateObfuscateConfig(sourceDir: 'nope'), fails('源码目录不存在'));
      expect(() => generateObfuscateConfig(sourceDir: 'pubspec.yaml'), fails('源码目录应为目录，实际是文件'));
      expect(() => generateObfuscateConfig(sourceDir: 'client/src'), fails('接口目录不存在'));
      expect(() => generateObfuscateConfig(sourceDir: 'client/src', apiDir: 'model.dart'),
          fails('接口目录应为目录，实际是文件'));
      expect(
          () => generateObfuscateConfig(sourceDir: 'client/src', apiDir: 'client/src/network'),
          fails('请改为 --api-dir network'));
      for (final dir in ['client', 'new/', r'new\']) {
        expect(() => generateObfuscateConfig(configFile: dir), fails('--config-file 应为文件'));
      }
      expect(() => generateObfuscateConfig(configFile: 'pubspec.yaml/a/b.json'), fails('是文件，不是目录'));
      expect(() => generateObfuscateConfig(configFile: 'pubspec.yaml'), fails('格式错误'));
      expect(() => applyObfuscation(configFile: 'nope.json'), fails('nope.json'));
      for (final blank in ['', ' ']) {
        expect(() => generateObfuscateConfig(sourceDir: blank), throwsFormatException);
        expect(() => applyObfuscation(configFile: blank), throwsFormatException);
      }
      expect(snapshot(), before);
    });

    test('existing custom config keeps its mappings and merges other api dirs', () {
      write('client/src/pay/api.dart', "const c = '/pay/list';\n");
      write('a.json', '{"pathMapping":{"/shop/list":"/fixed"}}');
      for (final dir in ['network', 'pay']) {
        generateObfuscateConfig(sourceDir: 'client/src', apiDir: dir, configFile: 'a.json');
      }
      expect(read('a.json')['pathMapping'].keys, ['/shop/list', '/pay/list']);
      expect(read('a.json')['pathMapping']['/shop/list'], '/fixed');
    });

    test('a custom source dir skips generated code but not a source folder named build', () {
      const marker = "const x = 'v_shopName_v';\n";
      write('packages/a/pubspec.yaml', 'name: a\n');
      for (final path in ['build/x.dart', '.dart_tool/x.dart', 'ios/Pods/x.java']) {
        write('packages/a/$path', marker);
      }
      write('packages/a/lib/build/x.dart', marker);
      generateObfuscateConfig(sourceDir: 'packages', apiDir: 'a/lib', configFile: 'a.json');
      expect(applyObfuscation(sourceDir: 'packages', configFile: 'a.json'), 1);
      expect(File('packages/a/lib/build/x.dart').readAsStringSync(), isNot(marker));
    });

    test('a failed write restores the files already changed', () {
      generateObfuscateConfig(sourceDir: 'client/src', apiDir: 'network', configFile: 'a.json');
      // model.dart 先写，network/api.dart 只读导致失败
      Process.runSync('chmod', ['444', 'client/src/network/api.dart']);
      final before = snapshot();
      expect(() => applyObfuscation(sourceDir: 'client/src', configFile: 'a.json'),
          fails('写入失败，未修改任何文件'));
      expect(snapshot(), before);
    }, skip: Platform.isWindows ? 'chmod is not available on Windows' : null);
  });

  group('command line', () {
    late Directory shared;
    late String cli;

    setUpAll(() {
      shared = Directory.systemTemp.createTempSync('obfuscate_cli_test_');
      cli = p.join(shared.path, 'cli.dill');
      final result = Process.runSync(
          Platform.resolvedExecutable, ['compile', 'kernel', p.join('bin', 'cli.dart'), '-o', cli]);
      if (result.exitCode != 0) fail('${result.stdout}${result.stderr}');
    });
    tearDownAll(() => shared.deleteSync(recursive: true));

    (int, String) run(List<String> args) {
      final result = Process.runSync(Platform.resolvedExecutable, [cli, 'obfuscate', ...args],
          stdoutEncoding: utf8, stderrEncoding: utf8);
      return (result.exitCode, '${result.stdout}${result.stderr}');
    }

    test('passes the path options and reports exit codes', () {
      write('my src/net/api.dart', "const a = '/shop/list';\n");
      const paths = ['--source-dir', 'my src', '--config-file=tool/a.json'];
      var (code, output) = run(['config', ...paths, '--api-dir', 'net']);
      expect(code, 0, reason: output);
      (code, output) = run(['apply', ...paths]);
      expect(code, 0, reason: output);
      expect(File('my src/net/api.dart').readAsStringSync(), isNot(contains('/shop/list')));

      (code, output) = run(['config', '--source-dir', 'nope']);
      expect((code, output.contains('源码目录不存在')), (1, true), reason: output);
      (code, output) = run(['config', '--source-dir', '']);
      expect((code, output.contains('--source-dir 不能为空')), (64, true), reason: output);
    });

    /// 全部文件的内容和目录，用来确认什么都没有改动
    Map<String, List<int>?> snapshot() => {
          for (final e in temp.listSync(recursive: true))
            p.relative(e.path, from: temp.path): e is File ? e.readAsBytesSync() : null,
        };

    test('config --dry-run previews a new file without writing', () {
      final before = snapshot();
      final (code, output) = run(['config', '--dry-run']);
      expect(code, 0, reason: output);
      expect(output, contains('将新建: '));
      expect(output, contains(p.join('lib', 'app_config.json')));
      expect(output, contains('新增接口 2 个，属性 1 个，根参数 4 个'));
      expect(output, contains('随机生成'));
      expect(snapshot(), before);
    });

    test('config --dry-run previews an update and keeps the file', () {
      write('lib/app_config.json',
          '{"extra":1,"pathMapping":{"/user/info":"/fixed"},"rootMapping":{"r_code_r":"","r_data_r":"a"}}');
      var before = snapshot();
      var (code, output) = run(['config', '--dry-run']);
      expect(code, 0, reason: output);
      expect(output, contains('将更新: '));
      expect(output, contains('新增接口 1 个，属性 1 个，根参数 3 个'));
      expect(snapshot(), before);

      expect(run(['config']).$1, 0);
      before = snapshot();
      (code, output) = run(['config', '--dry-run']);
      expect(code, 0, reason: output);
      expect(output, contains('内容不变'));
      expect(output, contains('新增接口 0 个，属性 0 个，根参数 0 个'));
      expect(snapshot(), before);
    });

    test('config --dry-run works with custom paths and creates no directory', () {
      write('my src/net/api.dart', "const a = '/shop/list';\n");
      final before = snapshot();
      final (code, output) = run([
        'config', '--dry-run', '--source-dir', 'my src', '--api-dir', 'net', //
        '--config-file', 'new/dir/a.json',
      ]);
      expect(code, 0, reason: output);
      expect(output, contains(p.join('new', 'dir', 'a.json')));
      expect(output, contains('新增接口 1 个，属性 0 个，根参数 4 个'));
      expect(snapshot(), before);
    });

    test('config --dry-run reports the same errors', () {
      write('bad.json', '{bad');
      write('list.json', '{"pathMapping":[]}');
      final before = snapshot();
      for (final (args, code) in [
        (['--source-dir', 'nope'], 1),
        (['--source-dir', 'pubspec.yaml'], 1),
        (['--source-dir', ''], 64),
        (['--api-dir', 'nope'], 1),
        (['--config-file', 'lib'], 1),
        (['--config-file', 'pubspec.yaml/a.json'], 1),
        (['--config-file', 'bad.json'], 1),
        (['--config-file', 'list.json'], 1),
      ]) {
        final preview = run(['config', '--dry-run', ...args]);
        expect(preview.$1, code, reason: '$args\n${preview.$2}');
        expect(preview, run(['config', ...args]));
      }
      expect(snapshot(), before);
    });

    test('--help shows the options and both layouts', () {
      final (code, output) = run(['--help']);
      expect(code, 0);
      for (final text in ['--source-dir', '--config-file', '--api-dir', '--dry-run', '默认结构', '自定义结构']) {
        expect(output, contains(text));
      }
    });
  });

  group('sensitive words', () {
    test('safe word list excludes sensitive, proper and short words', () {
      final words = WordsUtils.safeWords;
      expect(words.length, greaterThan(3000));
      for (final word in words) {
        expect(word, matches(RegExp(r'^[a-z]{3,}$')));
        expect(sensitiveHits(word), isEmpty, reason: word);
      }
      expect(words, isNot(contains('chinese')));
      expect(words, isNot(contains('tv')));
      expect(words, isNot(contains('switch')));
      expect(words, isNot(contains('hidden')));
      expect(words, isNot(contains('off')));
      for (var i = 0; i < 2000; i++) {
        expect(words, contains(WordsUtils.word()));
      }
    });

    test('detects sensitive names and paths without false positives', () {
      expect(sensitiveHits('freeMoney'), containsAll(['free', 'money']));
      expect(sensitiveHits('/pay/order'), containsAll(['pay', 'order']));
      expect(sensitiveHits('besexam'), ['sex']);
      expect(sensitiveHits('hiddenSwitch'), containsAll(['hidden', 'switch']));
      expect(sensitiveHits('/review/mode'), containsAll(['review', 'mode']));
      expect(sensitiveHits('modelHockey'), isEmpty);
      expect(sensitiveHits('skillAlphabet'), isEmpty);
      expect(sensitiveHits('/repay/{payId}'), isEmpty);
    });

    test('blocks words found in a generated app_config.json', () {
      // 来自一次实际生成结果中审出的敏感混淆值
      const flagged = {
        'shitGenius': 'shit',
        'coupAdmissionTerritory': 'coup',
        'theologyDeputyAcquire': 'theology',
        'whiteWithdraw': 'withdraw',
        'upstairsSample': 'sample',
        'developerFreshman': 'developer',
        'skullDevelopment': 'skull',
        'otherwiseDemonstrateCapacity': 'demonstrate',
        'buttYard': 'butt',
        'followSuck': 'suck',
        'estimatedExplicitEntrepreneur': 'explicit',
        'boilEvilGirl': 'evil',
        'autonomyMovement': 'autonomy',
        'sharpSanction': 'sanction',
        '/blow': 'blow',
        '/kid/survey': 'kid',
        '/seal/moderate': 'moderate',
        '/harassment/education': 'harassment',
      };
      final words = WordsUtils.safeWords;
      flagged.forEach((value, word) {
        expect(sensitiveHits(value), contains(word), reason: value);
        expect(words, isNot(contains(word)), reason: word);
      });
      expect(sensitiveHits('pushItem'), ['shit']);
      expect(words, isNot(contains('fucking')));
    });

    test('config keeps sensitive existing mappings and avoids new ones', () {
      write('lib/app_config.json',
          '{"pathMapping":{"/user/info":"/casino/bet"}}');
      generateObfuscateConfig();
      final config = readConfig();

      expect(config['pathMapping']['/user/info'], '/casino/bet');
      final generated = [
        config['pathMapping']['/user/{id}/detail'],
        ...config['propMapping'].values,
        ...config['rootMapping'].values,
      ];
      for (final value in generated) {
        expect(sensitiveHits(value as String), isEmpty, reason: value);
      }
    });
  });
}
