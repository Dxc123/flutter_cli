import 'dart:io';

import 'package:cli/cli_create_common.dart' as common;
import 'package:cli/cli_create_page.dart' as page;
import 'package:cli/cli_create_project/template_bundle.dart';
import 'package:cli/scaffold_templates.g.dart';
import 'package:cli/utils/cli_load_template_util.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// `create page` / `create common` 的模板内置在 CLI 中，离线也能使用。
void main() {
  final repoRoot = Directory.current.path;
  late Directory temp;
  late Directory original;

  setUp(() {
    original = Directory.current;
    temp = Directory.systemTemp.createTempSync('scaffold_templates_test_');
    Directory.current = temp.path;
  });

  tearDown(() {
    Directory.current = original.path;
    temp.deleteSync(recursive: true);
  });

  // 与 readTemplateSources 一致：忽略 macOS Finder 生成的 .DS_Store
  List<String> filesUnder(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => p.basename(f.path) != '.DS_Store')
      .map((f) => p.posix.joinAll(p.split(p.relative(f.path, from: dir))))
      .toList()
    ..sort();

  group('bundled scaffold templates', () {
    test('scaffold_templates.g.dart is up to date with scaffold_templates/', () {
      final sources = readTemplateSources(Directory(p.join(repoRoot, scaffoldTemplatesSourceDir)));
      final bundled = File(p.join(repoRoot, bundledScaffoldTemplatesPath)).readAsStringSync();
      expect(bundleScaffoldTemplates(sources), bundled,
          reason: '修改 scaffold_templates/ 后请执行 dart run tool/bundle_templates.dart');
    });

    test('match the files in scaffold_templates/ byte for byte (incl. \$ interpolation)', () {
      final root = p.join(repoRoot, scaffoldTemplatesSourceDir);
      for (final MapEntry(key: type, value: files) in scaffoldTemplates.entries) {
        for (final MapEntry(key: path, value: content) in files.entries) {
          expect(File(p.join(root, type, path)).readAsStringSync(), content, reason: '$type/$path');
        }
        expect(files.keys.toList()..sort(), filesUnder(p.join(root, type)));
      }
      expect(scaffoldTemplates['common']!['extension/date_time_extension.template'],
          contains(r'"${day.toString().padLeft(2, ' "'" '0' "'" ')}/"'));
    });

    test('common templates do not redefine GetX widget extensions', () {
      // GetX 4.x 的 WidgetPaddingX / WidgetMarginX / WidgetSliverBoxX 成员：同名会在同时导入时编译失败
      const getxMembers = [
        'paddingAll',
        'paddingSymmetric',
        'paddingOnly',
        'paddingZero',
        'marginAll',
        'marginSymmetric',
        'marginOnly',
        'marginZero',
        'sliverBox',
      ];
      final definition = RegExp(r'^\s*\w[\w<>?, ]*\s+(?:get\s+)?(' + getxMembers.join('|') + r')\b',
          multiLine: true);
      for (final MapEntry(key: path, value: content) in scaffoldTemplates['common']!.entries) {
        expect(definition.firstMatch(content)?.group(0), isNull, reason: path);
      }
    });

    test('contain exactly the bloc, common, page and riverpod types', () {
      expect(scaffoldTemplates.keys.toSet(), {'bloc', 'common', 'page', 'riverpod'});
      expect(scaffoldTemplates['bloc'], hasLength(9));
      expect(scaffoldTemplates['page'], hasLength(3));
      expect(scaffoldTemplates['common'], hasLength(24));
      expect(scaffoldTemplates['riverpod'], hasLength(21));
    });

    test('bundledTemplateLoader returns null for unknown templates', () async {
      expect(await bundledTemplateLoader('page')('nope.template'), isNull);
      expect(await bundledTemplateLoader('unknown')('index.template'), isNull);
      expect(await bundledTemplateLoader('common')('index.template'), contains('library common'));
    });
  });

  group('create page', () {
    test('writes the bundled templates without any loader or network', () async {
      expect(await page.createPage('zt_home', confirm: (_) => true), isTrue);

      final dir = p.join('modules', 'zt_home');
      expect(filesUnder(dir), [
        'bindings/zt_home_binding.dart',
        'controllers/zt_home_controller.dart',
        'views/zt_home_view.dart',
      ]);
      final view = File(p.join(dir, 'views', 'zt_home_view.dart')).readAsStringSync();
      expect(view, contains('class ZtHomeView extends GetView<ZtHomeController>'));
      expect(view, contains("import '../controllers/zt_home_controller.dart';"));
      final binding = File(p.join(dir, 'bindings', 'zt_home_binding.dart')).readAsStringSync();
      expect(binding, contains('class ZtHomeBinding extends Bindings'));
      expect(binding, contains('Get.lazyPut<ZtHomeController>'));
      for (final file in filesUnder(dir)) {
        expect(File(p.join(dir, file)).readAsStringSync(), isNot(contains('{{')), reason: file);
      }
    });
  });

  group('create common', () {
    test('writes every bundled template and nothing else', () async {
      expect(await common.createCommonStructure(confirm: (_) => true), isTrue);

      final written = filesUnder('common');
      // 模板文件 index.template → index.dart，其余 .template 同理
      final expected = [
        for (final path in scaffoldTemplates['common']!.keys) path.replaceAll('.template', '.dart'),
      ]..sort();
      expect(written, expected);
      expect(written, hasLength(24));

      for (final MapEntry(key: template, value: content) in scaffoldTemplates['common']!.entries) {
        final target = p.join('common', template.replaceAll('.template', '.dart'));
        expect(File(target).readAsStringSync(), content, reason: template);
      }
      expect(File(p.join('common', 'values', 'enums.dart')).readAsStringSync(), isEmpty);
      expect(File(p.join('common', 'index.dart')).readAsStringSync(),
          contains("export 'api/index.dart';"));
    });
  });

  group('cli binary', () {
    final script = p.join(repoRoot, 'bin', 'cli.dart');

    Future<ProcessResult> runCli(List<String> args) => Process.run(
          Platform.resolvedExecutable,
          [script, ...args],
          workingDirectory: temp.path,
          // 指向一个空的 HOME / PUB_CACHE：没有模板缓存，也访问不到任何网络代理
          environment: {
            'HOME': temp.path,
            'PUB_CACHE': p.join(temp.path, '.pub-cache'),
            'HTTPS_PROXY': 'http://127.0.0.1:1',
            'HTTP_PROXY': 'http://127.0.0.1:1',
          },
        );

    test('create page and create common succeed offline', () async {
      final pageResult = await runCli(['create', 'page:zt_home']);
      expect(pageResult.exitCode, 0, reason: '${pageResult.stdout}${pageResult.stderr}');
      expect(
          File(p.join(temp.path, 'modules', 'zt_home', 'views', 'zt_home_view.dart')).existsSync(),
          isTrue);

      final commonResult = await runCli(['create', 'common']);
      expect(commonResult.exitCode, 0, reason: '${commonResult.stdout}${commonResult.stderr}');
      expect(File(p.join(temp.path, 'common', 'routers', 'names.dart')).existsSync(), isTrue);
      // 旧版本下载成功后会把模板缓存到 PUB_CACHE 下；内置模板不应再产生缓存
      expect(
          Directory(p.join(temp.path, '.pub-cache', 'global_packages', 'cli', '.template_cache'))
              .existsSync(),
          isFalse);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('warns that a legacy template cache is ignored', () async {
      File(p.join(temp.path, '.pub-cache', 'global_packages', 'cli', '.template_cache', 'page',
          'views', 'view.template'))
        ..createSync(recursive: true)
        ..writeAsStringSync('// customised in the old cache');

      final result = await runCli(['create', 'page:zt_home']);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect('${result.stdout}', contains('旧版本的模板缓存'));
      final view = File(p.join(temp.path, 'modules', 'zt_home', 'views', 'zt_home_view.dart'))
          .readAsStringSync();
      expect(view, isNot(contains('customised in the old cache')));
      expect(view, contains('class ZtHomeView'));
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
