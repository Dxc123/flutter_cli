import 'dart:io';

import 'package:cli/cli_create_project/templates.g.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// bin/cli.dart 的命令分发、选项校验和退出码。
void main() {
  late Directory shared;
  late String cli;
  late Directory temp;

  setUpAll(() {
    // 只编译一次，后面每次调用直接运行 kernel
    shared = Directory.systemTemp.createTempSync('bloc_cli_test_');
    cli = p.join(shared.path, 'cli.dill');
    final result = Process.runSync(
        Platform.resolvedExecutable, ['compile', 'kernel', p.join('bin', 'cli.dart'), '-o', cli]);
    if (result.exitCode != 0) fail('${result.stdout}${result.stderr}');
  });
  tearDownAll(() => shared.deleteSync(recursive: true));

  setUp(() => temp = shared.createTempSync('case_'));

  File file(String path) => File(p.join(temp.path, path));
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  /// 只写入 Bloc 模板中 CLI 会读取或修改的文件
  void writeBlocProject() {
    write('pubspec.yaml',
        'name: shop\ndependencies:\n  flutter_bloc: any\n  get_it: any\n  go_router: any\n');
    for (final path in [
      'lib/app/di.dart',
      'lib/app/router/app_router.dart',
      'lib/app/router/routes.dart',
      'lib/api/api_exception.dart',
      'lib/api/api_paths.dart',
    ]) {
      write(path, projectTemplates['bloc']![path]!);
    }
  }

  Map<String, String> snapshot() => {
        for (final f in temp.listSync(recursive: true).whereType<File>())
          p.relative(f.path, from: temp.path): f.readAsStringSync(),
      };

  Future<(int, String)> run(String command) async {
    final process = await Process.start(
        Platform.resolvedExecutable, [cli, ...command.split(' ')],
        workingDirectory: temp.path);
    await process.stdin.close();
    final out = process.stdout.transform(systemEncoding.decoder).join();
    final err = process.stderr.transform(systemEncoding.decoder).join();
    return (await process.exitCode, '${await out}${await err}');
  }

  test('create page follows the style of the current project', () async {
    writeBlocProject();
    var (code, output) = await run('create page:order');
    expect(code, 0, reason: output);
    expect(file('lib/features/order/presentation/pages/order_page.dart').existsSync(), isTrue);
    expect(file('lib/app/di.dart').readAsStringSync(), contains('OrderRepository'));
    expect(Directory(file('modules').path).existsSync(), isFalse);

    // --page 写法和 -t getx
    (code, output) = await run('create --page cart');
    expect(code, 0, reason: output);
    expect(file('lib/features/cart/presentation/pages/cart_page.dart').existsSync(), isTrue);
    (code, output) = await run('create page:home -t getx');
    expect(code, 0, reason: output);
    expect(file('modules/home/views/home_view.dart').existsSync(), isTrue);
  });

  test('create page keeps the GetX layout outside Bloc projects', () async {
    write('pubspec.yaml', 'name: shop\ndependencies:\n  get: any\n');
    var (code, output) = await run('create page:home');
    expect(code, 0, reason: output);
    expect(file('modules/home/views/home_view.dart').existsSync(), isTrue);
    expect(Directory(file('lib').path).existsSync(), isFalse);

    // 其余命令只支持 Bloc 项目
    final before = snapshot();
    for (final command in ['create cubit:home', 'create page:home on user', 'generate locales']) {
      (code, output) = await run(command);
      expect(code, 1, reason: '$command\n$output');
    }
    expect(snapshot(), before);
  });

  test('an unreadable pubspec.yaml does not break GetX pages', () async {
    for (final bytes in [
      [...'name: shop\n# '.codeUnits, 0xd6, 0xd0, 0x0a], // GBK
      'name: [\n'.codeUnits,
    ]) {
      file('pubspec.yaml').writeAsBytesSync(bytes);
      var (code, output) = await run('create page:home -y');
      expect(code, 0, reason: output);
      expect(file('modules/home/views/home_view.dart').existsSync(), isTrue);
      (code, output) = await run('create cubit:home');
      expect(code, 1, reason: output);
      expect(output, allOf(contains('pubspec.yaml'), isNot(contains('#0'))));
    }
  });

  test('global flags never run together with a subcommand', () async {
    writeBlocProject();
    write('assets/images/unused.png', 'png');
    final before = snapshot();
    for (final command in [
      'create page:order -d',
      'install dio -m',
      'remove dio -x',
      'sort . -l',
      'generate locales -a',
      'init -t bloc -c',
      '-d create page:order',
      'install http -dev',
    ]) {
      final (code, output) = await run('$command -y');
      expect(code, 64, reason: '$command\n$output');
      expect(output, contains('一起使用'), reason: command);
    }
    // 拼错的子命令
    final (code, output) = await run('instal http -dy');
    expect(code, 64, reason: output);
    expect(output, contains('instal'));
    expect(snapshot(), before);
  });

  test('usage errors exit with 64 and write nothing', () async {
    writeBlocProject();
    final before = snapshot();
    for (final command in [
      'create page:Order',
      'create page:order --org com.x',
      'create page:order -t riverpod',
      'create common --bloc',
      'generate',
      'generate model:order',
      'generate widget:order',
      'install',
      'remove',
      'sort',
      'init extra -t bloc',
      'init -t vue',
    ]) {
      final (code, output) = await run(command);
      expect(code, 64, reason: '$command\n$output');
    }
    expect(snapshot(), before);
  });

  test('refuses to overwrite without -y when stdin is closed', () async {
    writeBlocProject();
    const page = 'lib/features/order/presentation/pages/order_page.dart';
    write(page, '// mine\n');
    final before = snapshot();
    var (code, output) = await run('create page:order');
    expect(code, 1, reason: output);
    expect(output, contains('-y'));
    expect(snapshot(), before);

    (code, output) = await run('create page:order -y');
    expect(code, 0, reason: output);
    expect(file(page).readAsStringSync(), contains('class OrderPage'));
  });

  test('model generation without Flutter keeps the files and reports the manual step', () async {
    writeBlocProject();
    write('order.json', '{"id": 1}');
    var (code, output) =
        await run('generate model with order.json --flutter ${p.join(temp.path, 'missing')}');
    expect(code, 1, reason: output);
    expect(output, contains('dart run build_runner build'));
    expect(file('lib/models/order/order.dart').existsSync(), isTrue);

    (code, output) = await run('generate model with order.json --no-build');
    expect(code, 0, reason: output);
  });

  test('sort rewrites imports in place', () async {
    write('pubspec.yaml', 'name: shop\n');
    write('lib/a.dart', "import 'b.dart';\nimport 'dart:io';\n\nvoid main() {}\n");
    final (code, output) = await run('sort .');
    expect(code, 0, reason: output);
    expect(file('lib/a.dart').readAsStringSync(),
        "import 'dart:io';\n\nimport 'b.dart';\n\nvoid main() {}\n");
  });
}
