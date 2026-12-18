import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_obfuscate/obfuscate.dart';
import 'package:cli/cli_obfuscate/sensitive_words.dart';
import 'package:cli/cli_obfuscate/words_utils.dart';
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
