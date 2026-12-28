import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/template_renderer.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:cli/cli_riverpod/create_feature.dart';
import 'package:cli/cli_riverpod/request_models.dart';
import 'package:cli/utils/cli_confirm.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _orderModel = '''
class Order {
  factory Order.fromJson(Map<String, dynamic> json) => throw 0;
}

class OrderDraft {}
''';

/// Riverpod 项目的 create page / provider / widget / datasource / repository / api。
void main() {
  late Directory temp;
  late List<String> commands;

  File file(String path) => File(p.join(temp.path, path));
  String read(String path) => file(path).readAsStringSync();
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  void replace(String path, String from, String to) {
    expect(read(path), contains(from));
    write(path, read(path).replaceAll(from, to));
  }

  /// 在 core/models 中添加业务模型并从 index.dart 导出。
  void writeModels(String source) {
    write('lib/core/models/order_models.dart', source);
    final index = read('lib/core/models/index.dart');
    write('lib/core/models/index.dart', "$index\nexport 'order_models.dart';\n");
  }

  Map<String, String> snapshot() => {
        for (final f in temp.listSync(recursive: true).whereType<File>())
          p.posix.joinAll(p.split(p.relative(f.path, from: temp.path))): f.readAsStringSync(),
      };

  /// [path] 声明的名称，包括 export 的文件、part 和扩展的成员。
  Set<String> declaredNames(String path) {
    if (path.endsWith('app_localizations.dart')) return {'AppLocalizations'}; // 由 gen-l10n 生成
    if (path.endsWith('.g.dart')) return {}; // 由 build_runner 生成
    final source = read(path);
    return {
      for (final m in RegExp(r'^(?:\w+ )*(?:class|enum|mixin|extension|typedef) (\w+)', multiLine: true)
          .allMatches(source))
        m[1]!,
      for (final m in RegExp(r'^(?:final|const|\w+[\w<>, ]*\??) (\w+)(?: =|\()', multiLine: true)
          .allMatches(source))
        m[1]!,
      for (final extension in RegExp(r'^extension [^{]*\{.*?^\}', multiLine: true, dotAll: true)
          .allMatches(source))
        for (final m in RegExp(r'(\w+)(?:\(| =>)').allMatches(extension[0]!)) m[1]!,
      for (final m in RegExp(r"^(?:export|part) '(?:package:shop/)?([^':]+)'", multiLine: true)
          .allMatches(source))
        ...declaredNames(m[0]!.contains('package:')
            ? 'lib/${m[1]}'
            : p.posix.normalize(p.posix.join(p.posix.dirname(path), m[1]))),
    };
  }

  final projectImport = RegExp(r"^import '(package:shop/|(?!\w+:))([^']+)'.*;$", multiLine: true);

  /// [path] 中的项目内 import → 能用到的名称。
  Map<String, Set<String>> importedNames(String path, String source) => {
        for (final m in projectImport.allMatches(source))
          m[0]!: declaredNames(m[1]!.isNotEmpty
              ? 'lib/${m[2]}'
              : p.posix.normalize(p.posix.join(p.posix.dirname(path), m[2]))),
      };

  /// 生成的文件 [path] 的 import 问题：没有用到，或用到的项目内的类（[types]）没有导入。
  List<String> importProblems(String path, String source, Set<String> types) {
    final imports = importedNames(path, source);
    final code = source.replaceAll(projectImport, '');
    final used = {
      for (final m in RegExp(r'\b[A-Z]\w*').allMatches(code.replaceAll(RegExp('//.*'), ''))) m[0]!,
    };
    final needed = {
      for (final MapEntry(key: import, value: names) in imports.entries)
        import: names.where((name) => RegExp('\\b$name\\b').hasMatch(code)).toSet(),
    };
    return [
      for (final MapEntry(key: import, value: names) in needed.entries)
        if (names.isEmpty)
          '没有用到 $import'
        else if (imports.entries.any((e) =>
            e.key != import && e.value.length > imports[import]!.length && e.value.containsAll(names)))
          '重复 $import',
      for (final name in used.intersection(types))
        if (!declaredNames(path).contains(name) &&
            !imports.values.any((names) => names.contains(name)))
          '没有导入 $name',
    ];
  }

  /// lib/core、lib/features 中声明的类型。
  Set<String> projectTypes() => {
        for (final path in snapshot().keys)
          if (path.endsWith('.dart') && path.startsWith(RegExp('lib/(core|features)/')))
            for (final name in declaredNames(path))
              if (name.startsWith(RegExp('[A-Z]'))) name,
      };

  /// 执行命令并返回新增或改动的文件；默认不允许出现确认提示。执行过的后续步骤记录在 [commands]。
  Future<Map<String, String>> run(
    String words, {
    String? param,
    bool sync = false,
    bool global = false,
    bool local = false,
    bool provider = true,
    Confirm? confirm,
  }) async {
    final before = snapshot();
    commands = [];
    Future<bool> record(String name) async {
      commands.add(name);
      return true;
    }

    final ok = await runRiverpodCreate(
      FlutterProject.require(temp, {ProjectType.riverpod}),
      CommandArgs.parse(words.split(' ')),
      options: RiverpodCreateOptions(
          param: param, sync: sync, global: global, local: local, provider: provider),
      confirm: confirm ?? (message) => fail('unexpected confirmation: $message'),
      runGenL10n: () => record('gen-l10n'),
      runBuildRunner: () => record('build_runner'),
    );
    expect(ok, isTrue);
    final changed = {
      for (final MapEntry(:key, :value) in snapshot().entries)
        if (before[key] != value) key: value,
    };
    final types = projectTypes();
    for (final MapEntry(:key, :value) in changed.entries) {
      expect(value, isNot(contains('{{')), reason: key);
      expect(value, isNot(contains('\n\n\n')), reason: key);
      expect(value, isNot(endsWith('\n\n')), reason: key);
      if (!before.containsKey(key) && key.endsWith('.dart')) {
        expect(importProblems(key, value, types), isEmpty, reason: key);
      }
    }
    return changed;
  }

  /// 执行命令并返回输出，确认所有提示。
  Future<String> outputOf(String words, {String? param, bool provider = true}) async {
    final output = <String>[];
    await runZoned(() => run(words, param: param, provider: provider, confirm: (_) => true),
        zoneSpecification: ZoneSpecification(print: (_, __, ___, line) => output.add(line)));
    return output.join('\n');
  }

  /// 执行失败且没有写入任何文件。
  Future<void> rejects(Future<Object?> Function() action, Matcher error) async {
    final before = snapshot();
    await expectLater(action(), throwsA(error));
    expect(snapshot(), before);
  }

  Matcher cliError(String message) =>
      isA<CliException>().having((e) => e.message, 'message', contains(message));
  Matcher formatError(String message) =>
      isA<FormatException>().having((e) => e.message, 'message', contains(message));

  setUp(() {
    temp = Directory.systemTemp.createTempSync('riverpod_create_test_');
    renderTemplates(projectTemplates['riverpod']!, projectName: 'shop', db: false).forEach(write);
    write(
        'pubspec.yaml',
        'name: shop\ndependencies:\n  flutter_riverpod: ^2.6.1\n  go_router: any\n  dio: any\n'
            '  json_annotation: any\ndev_dependencies:\n  flutter_test:\n    sdk: flutter\n'
            '  build_runner: any\n  json_serializable: any\n');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  const orderDir = 'lib/features/order';
  const remote = '$orderDir/providers/datasources/order_remote_data_source.dart';
  const dependencies = '$orderDir/providers/order_repository_provider.dart';

  group('page', () {
    test('creates a paged list and wires the api, route, l10n and test', () async {
      final changed = await run('page:order');
      expect(
          changed.keys,
          unorderedEquals([
            '$orderDir/pages/order_page.dart',
            '$orderDir/providers/order_provider.dart',
            '$orderDir/providers/models/order_state.dart',
            remote,
            dependencies,
            'test/features/order/order_provider_test.dart',
            'lib/core/api/order_api.dart',
            'lib/core/api/index.dart',
            'lib/app/router/route_names.dart',
            'lib/app/router/app_router.dart',
            'lib/l10n/app_en.arb',
            'lib/l10n/app_zh.arb',
            'lib/l10n/app_zh_Hant.arb',
          ]));
      expect(commands, ['gen-l10n']);

      final provider = read('$orderDir/providers/order_provider.dart');
      expect(
          provider,
          startsWith("import 'package:flutter_riverpod/flutter_riverpod.dart';\n\n"
              "import 'package:shop/core/error/app_error.dart';\n"
              "import 'package:shop/features/auth/providers/auth_session_provider.dart';\n"
              "import 'models/order_state.dart';\n"
              "import 'order_repository_provider.dart';\n\n"
              'final orderProvider =\n'
              '    AsyncNotifierProvider.autoDispose<OrderNotifier, OrderState>(OrderNotifier.new);\n'));
      expect(provider, contains('class OrderNotifier extends AutoDisposeAsyncNotifier<OrderState> {'));
      expect(provider, contains('ref.watch(authSessionProvider).valueOrNull;'));
      expect(provider, contains('ref.watch(orderRemoteDataSourceProvider).fetchList(page: 1);'));

      expect(read(remote), contains('OrderApi.list,\n      data: ApiRequestPagePageSizeModel('));
      expect(read('lib/core/api/order_api.dart'),
          contains("static const String list = '/order/list';"));
      expect(read('lib/core/api/index.dart'),
          contains("export 'auth_api.dart';\nexport 'order_api.dart';\nexport 'user_api.dart';"));
      expect(read(dependencies), contains('OrderRemoteDataSource(ref.watch(apiClientProvider)),'));

      expect(
          read('lib/app/router/route_names.dart'),
          endsWith("\n  static const order = 'order';\n  static const orderPath = '/order';\n}\n"));
      expect(
          read('lib/app/router/app_router.dart'),
          contains('      GoRoute(\n'
              '        name: RouteNames.order,\n'
              '        path: RouteNames.orderPath,\n'
              '        builder: (context, state) => const OrderPage(),\n'
              '      ),\n    ],\n'));

      final page = read('$orderDir/pages/order_page.dart');
      expect(page, contains('title: Text(AppLocalizations.of(context).orderTitle),'));
      expect(page, contains('const AppEmptyView()'));
      expect(page, contains('onRetry: () => ref.invalidate(orderProvider),'));
      // 用构建时的 state 判断时，滚动中加载失败会反复请求
      expect(page, contains('final latest = ref.read(orderProvider).valueOrNull;'));
      for (final arb in ['lib/l10n/app_en.arb', 'lib/l10n/app_zh.arb']) {
        expect(jsonDecode(read(arb)), containsPair('orderTitle', 'Order'), reason: arb);
      }

      // 按规范替换 Dio 的 HttpClientAdapter，连同解析一起测到
      final testCode = read('test/features/order/order_provider_test.dart');
      expect(testCode, contains("import 'package:shop/features/order/providers/order_provider.dart';"));
      expect(testCode, contains("import '../../support/api_adapter.dart';"));
      expect(testCode, contains('      OrderApi.list: (body) => {\n        \'code\': 0,'));
      expect(testCode, contains('dioProvider.overrideWithValue(Dio()..httpClientAdapter = adapter),'));
      expect(testCode, contains('class _SignedInNotifier extends AuthSessionNotifier {'));
    });

    test('running again changes nothing', () async {
      await run('page:order');
      await run('page:order_detail on order', param: 'order_id');
      expect(await run('page:order'), isEmpty);
      expect(await run('page:order_detail on order', param: 'orderId'), isEmpty);
      expect(commands, isEmpty);
    });

    test('--param creates a family provider and a path parameter', () async {
      await run('page:order');
      final changed = await run('page:order_detail on order', param: 'order_id');
      // 数据源和依赖整个模块共用
      expect(changed.keys, contains(remote));
      expect(changed.keys, isNot(contains(dependencies)));
      expect(commands, ['gen-l10n', 'build_runner']);

      final provider = read('$orderDir/providers/order_detail_provider.dart');
      expect(
          provider,
          contains('final orderDetailProvider = AsyncNotifierProvider.autoDispose\n'
              '    .family<OrderDetailNotifier, OrderDetailState, String>(OrderDetailNotifier.new);'));
      expect(provider, contains('extends AutoDisposeFamilyAsyncNotifier<OrderDetailState, String>'));
      expect(provider, contains('.fetchDetail(arg);'));
      expect(read(remote), contains('Future<Map<String, dynamic>> fetchDetail(String orderId) async {'));
      expect(read('lib/core/models/api_request_models.dart'),
          contains('class ApiRequestOrderIdModel {'));

      expect(read('$orderDir/pages/order_detail_page.dart'),
          contains('const OrderDetailPage({super.key, required this.orderId});'));
      expect(read('lib/app/router/route_names.dart'),
          contains("static const orderDetailPath = '/order/detail/:orderId';"));
      expect(read('lib/app/router/app_router.dart'),
          contains("OrderDetailPage(orderId: state.pathParameters['orderId']!),"));
    });

    test('--sync creates form state without a data source', () async {
      final changed = await run('page:order_create on order', sync: true);
      expect(changed.keys, isNot(contains(remote)));
      expect(read('$orderDir/providers/order_create_provider.dart'),
          contains('class OrderCreateNotifier extends AutoDisposeNotifier<OrderCreateState> {'));
      // 只监听用到的字段；失败时提示
      final page = read('$orderDir/pages/order_create_page.dart');
      expect(page, contains('ref.watch(orderCreateProvider.select((state) => state.submitting));'));
      expect(page, contains('if (error != null) AppDialogs.toast(error.message(l10n));'));
      expect(read('$orderDir/providers/order_create_provider.dart'),
          contains('Future<AppErrorKind?> submit() async {'));

      await run('page:order_edit on order', sync: true, param: 'id');
      final provider = read('$orderDir/providers/order_edit_provider.dart');
      expect(provider, contains('    .family<OrderEditNotifier, OrderEditState, String>('));
      expect(provider, contains('  OrderEditState build(String arg) {'));
      expect(read('test/features/order/order_edit_provider_test.dart'),
          contains("orderEditProvider('1')"));
    });

    test('--no-provider only creates the page and route', () async {
      final changed = await run('page:about on settings', provider: false);
      expect(
          changed.keys,
          unorderedEquals([
            'lib/features/settings/pages/about_page.dart',
            'lib/app/router/route_names.dart',
            'lib/app/router/app_router.dart',
            'lib/l10n/app_en.arb',
            'lib/l10n/app_zh.arb',
            'lib/l10n/app_zh_Hant.arb',
          ]));
      final page = read('lib/features/settings/pages/about_page.dart');
      expect(page, contains('class AboutPage extends StatelessWidget {\n'
          '  const AboutPage({super.key});\n\n  @override'));
      expect(page, contains('.settingsAboutTitle'));
      expect(read('lib/app/router/route_names.dart'), contains("aboutPath = '/settings/about';"));
    });

    test('a failed submit is left to the page when errors have no text', () async {
      replace('lib/core/error/app_error.dart', 'AppErrorKind errorKindOf(', 'AppErrorKind kindOf(');
      await run('page:order_create on order', sync: true);
      expect(read('$orderDir/providers/models/order_create_state.dart'),
          allOf(startsWith('/// 页面状态'), contains('final Object? error;')));
      final page = read('$orderDir/pages/order_create_page.dart');
      expect(page, contains('// 在此提示失败原因'));
      expect(page, isNot(contains('l10n =')));
    });

    test('uses the exported entity, and Map when there is none', () async {
      write('lib/core/models/order.dart', _orderModel);
      write('lib/core/models/index.dart',
          "${read('lib/core/models/index.dart')}export 'order.dart' hide OrderDraft;\n");
      await run('page:order');
      expect(read(remote), contains('parseList(raw, Order.fromJson)'));
      expect(read('$orderDir/providers/models/order_state.dart'), contains('final List<Order> items;'));
      // 不确定能否从空 JSON 解析的模型用 Fake 代替
      expect(
          read('test/features/order/order_provider_test.dart'),
          allOf(contains('class _FakeOrder extends Fake implements Order {}'),
              contains('orderRemoteDataSourceProvider.overrideWithValue(source),')));

      await run('page:coupon on order');
      expect(read(remote), contains('Future<List<Map<String, dynamic>>> fetchCouponList('));

      // 由接口实体转换的模型能从空 JSON 解析
      replace('lib/core/models/order.dart', 'class OrderDraft {}', '''
class OrderDetail {
  factory OrderDetail.fromEntity(Object? entity) => throw 0;
  factory OrderDetail.fromJson(Map<String, dynamic> json) => throw 0;
}''');
      await run('page:order_detail on order', param: 'id');
      expect(read('test/features/order/order_detail_provider_test.dart'),
          allOf(contains('isA<OrderDetail>()'), contains('FixtureAdapter')));
    });

    test('ignores a model that index.dart does not show', () async {
      write('lib/core/models/order.dart', _orderModel);
      write('lib/core/models/index.dart',
          "${read('lib/core/models/index.dart')}export 'order.dart' show OrderDraft;\n");
      await run('page:order');
      expect(read('$orderDir/providers/models/order_state.dart'),
          contains('final List<Map<String, dynamic>> items;'));
    });

    test('ignores a model whose fromJson does not take a map', () async {
      writeModels('''
class Order {
  factory Order.fromJson(String source) => throw 0;
}

class OrderDetail<T> {
  factory OrderDetail.fromJson(Map<String, dynamic> json, T Function(Object?) data) => throw 0;
}

class OrderItem {
  factory OrderItem.fromJson(Map<String, Object?> json, {bool strict = false}) => throw 0;
}
''');
      await run('page:order');
      await run('page:order_detail on order', param: 'id');
      await run('page:order_item on order');
      final source = read(remote);
      expect(source, contains('Future<List<Map<String, dynamic>>> fetchList('));
      expect(source, contains('Future<Map<String, dynamic>> fetchDetail('));
      expect(source, contains('Future<List<OrderItem>> fetchItemList('));
    });

    test('rejects a state class that the models already use', () async {
      writeModels('enum OrderState { paid }\n');
      await rejects(() => run('page:order'), cliError('OrderState'));
    });

    test('titles avoid an existing message with placeholders', () async {
      write('lib/l10n/app_en.arb',
          read('lib/l10n/app_en.arb').replaceFirst('{', '{\n  "orderTitle": "{count} orders",'));
      await run('page:order');
      expect(read('$orderDir/pages/order_page.dart'), contains('.orderPageTitle)'));
      expect(jsonDecode(read('lib/l10n/app_en.arb')), containsPair('orderPageTitle', 'Order'));
    });

    test('switches from Map to a model that is generated later', () async {
      await run('repository:order');
      await run('page:order');
      write('lib/core/models/order.dart', _orderModel);
      write('lib/core/models/index.dart',
          "${read('lib/core/models/index.dart')}export 'order.dart';\n");
      await run('page:order', confirm: (_) => true);
      expect(read(remote), contains('parseList(raw, Order.fromJson)'));
      expect(read('$orderDir/providers/models/order_state.dart'), contains('final List<Order> items;'));
      final repository = read('$orderDir/providers/repositories/order_repository.dart');
      expect(repository, contains("import 'package:shop/core/models/index.dart';"));
      expect(repository, contains('  Future<List<Order>> fetchList({required int page});'));
      expect(await run('page:order'), isEmpty);

      // 改过的方法不动
      replace(remote, 'pageSize: 20', 'pageSize: 50');
      replace(remote, 'List<Order>', 'List<Map<String, dynamic>>');
      final before = read(remote);
      await run('page:order', confirm: (_) => true);
      expect(read(remote), before);
    });

    test('keeps a customised provider when its page is created later', () async {
      for (final (command, param, sync) in [
        ('order', null, false),
        ('order_detail on order', 'id', false),
        ('order_create on order', null, true),
        ('order_edit on order', 'id', true),
      ]) {
        await run('provider:$command', param: param, sync: sync);
        final path = '$orderDir/providers/${command.split(' ').first}_provider.dart';
        write(path, '${read(path)}// mine\n');
        final changed = await run('page:$command', param: param, sync: sync);
        expect(changed.keys, isNot(contains(path)), reason: command);
        expect(changed.keys, contains('$orderDir/pages/${command.split(' ').first}_page.dart'));
        expect(await run('page:$command', param: param, sync: sync), isEmpty, reason: command);
      }
      // 全局 Provider 重复执行时也不会变成 autoDispose
      await run('provider:cart', global: true);
      await run('page:cart');
      expect(await run('page:cart'), isEmpty);

      // 参数形式不同、或提交需要参数的 Provider 不能沿用
      await run('provider:order_item on order');
      await run('provider:order_pay on order', sync: true);
      replace('$orderDir/providers/order_pay_provider.dart', 'submit()', 'submit({required int amount})');
      for (final (name, param, sync) in [('order_item', 'id', false), ('order_pay', null, true)]) {
        final questions = <String>[];
        final changed = await run('page:$name on order', param: param, sync: sync, confirm: (message) {
          questions.add(message);
          return false;
        });
        expect(questions, hasLength(1), reason: name);
        expect(changed, isEmpty, reason: name);
      }
    });

    test('goes through the repository when the module has one', () async {
      await run('repository:order');
      await run('page:order');
      expect(read('$orderDir/providers/order_provider.dart'),
          contains('ref.watch(orderRepositoryProvider).fetchList(page: 1);'));
      expect(read('test/features/order/order_provider_test.dart'),
          contains('class _FakeOrderRepository extends Fake implements OrderRepository {'));

      // 新方法同时加到数据源、仓库接口和实现
      await run('page:order_coupon on order');
      expect(read(remote), contains('fetchCouponList({required int page}) async {'));
      final repository = read('$orderDir/providers/repositories/order_repository.dart');
      expect(repository,
          contains('  Future<List<Map<String, dynamic>>> fetchCouponList({required int page});'));
      expect(repository, contains('_remote.fetchCouponList(page: page);'));
    });

    test('only adds the method of the page to the repository', () async {
      await run('repository:order');
      replace(remote, '  final ApiClient _client;\n',
          '  final ApiClient _client;\n\n  Future<void> warmUp() async {}\n');
      await run('page:order_coupon on order');
      final repository = read('$orderDir/providers/repositories/order_repository.dart');
      expect(repository, allOf(contains('fetchCouponList'), isNot(contains('warmUp'))));

      // 仓库中已有的方法不能按页面的方式调用
      replace('$orderDir/providers/repositories/order_repository.dart',
          'fetchCouponList({required int page})', 'fetchCouponList(String userId)');
      await rejects(() => run('provider:order_coupon on order'), cliError('order_repository.dart'));
    });

    test('accepts nullable details and other ways to write the core classes', () async {
      await run('datasource:order');
      replace(remote, 'Future<Map<String, dynamic>> fetchDetail', 'Future<Map<String, dynamic>?> fetchDetail');
      replace('lib/core/network/api_client.dart', '  final Dio _dio;\n',
          '  final Dio _dio;\n\n  Future<ApiResponse<T>> get<T>(String path, T Function(Object?) parser) =>\n'
              "      request<T>(path, parser: parser, method: 'GET');\n");
      replace(
          'lib/core/error/app_error.dart',
          'enum AppErrorKind { network, timeout, unauthorized, badRequest, server, unknown }',
          "enum AppErrorKind {\n  network('n'), timeout('t'), unauthorized('u'), badRequest('b'), server('s'), "
              "unknown('x');\n  const AppErrorKind(this.code);\n  final String code;\n}");
      await run('page:order_detail on order', param: 'id');
      expect(read('$orderDir/providers/models/order_detail_state.dart'),
          contains('copyWith({Map<String, dynamic>? data})'));
      expect(read('$orderDir/providers/order_detail_provider.dart'), contains('authSessionProvider'));
    });

    test('falls back to plain widgets and text when the project has none', () async {
      for (final view in ['empty', 'error', 'loading']) {
        file('lib/core/widgets/app_${view}_view.dart').deleteSync();
      }
      file('l10n.yaml').deleteSync();
      final changed = await run('page:order_item');
      expect(changed.keys.where((path) => path.endsWith('.arb')), isEmpty);
      expect(commands, isEmpty);
      final page = read('lib/features/order_item/pages/order_item_page.dart');
      expect(page, contains("title: const Text('Order Item'),"));
      expect(page, contains('const Center(child: CircularProgressIndicator())'));
      expect(page, contains('icon: const Icon(Icons.refresh),'));
      expect(page, isNot(contains('core/widgets')));
    });

    test('only uses core classes that fit the generated code', () async {
      replace('lib/core/widgets/app_error_view.dart', 'final Object error;', 'final AppError error;');
      await run('page:order');
      expect(read('$orderDir/pages/order_page.dart'), isNot(contains('AppErrorView')));

      replace('lib/core/network/api_client.dart', 'Future<ApiResponse<T>> request<T>(', 'Future<T> request<T>(');
      await rejects(() => run('page:cart'), cliError('ApiResponse<T>'));
    });

    test('follows the import lint of the project', () async {
      write('analysis_options.yaml', 'linter:\n  rules:\n    prefer_relative_imports: true\n');
      await run('page:order');
      expect(read('$orderDir/pages/order_page.dart'),
          contains("import '../../../core/widgets/app_empty_view.dart';"));
      expect(read('$orderDir/pages/order_page.dart'), isNot(contains('package:shop/')));
      // lib 之外只能用 package
      expect(read('test/features/order/order_provider_test.dart'), contains('package:shop/'));

      write('analysis_options.yaml', 'linter:\n  rules:\n    - always_use_package_imports\n');
      await run('page:cart');
      expect(read('lib/features/cart/pages/cart_page.dart'),
          contains("import 'package:shop/features/cart/providers/cart_provider.dart';"));
      expect(read('lib/features/cart/pages/cart_page.dart'), isNot(contains("import '../")));
    });

    test('pages of the auth module do not require a session', () async {
      await run('page:invite on auth');
      expect(read('lib/features/auth/providers/invite_provider.dart'),
          isNot(contains('authSessionProvider')));
      expect(read('test/features/auth/invite_provider_test.dart'), isNot(contains('_FakeSession')));
    });

    test('skips the test when a class cannot be faked', () async {
      replace('lib/core/models/auth_models.dart', 'class Session', 'final class Session');
      final changed = await run('page:order');
      expect(changed.keys.where((path) => path.startsWith('test/features')), isEmpty);
    });

    test('fakes the data source when the network layer has another shape', () async {
      replace('lib/core/network/api_client.dart', 'ApiClient(ref.watch(dioProvider))',
          'ApiClient(ref.watch(dioProvider), codec: codec)');
      await run('page:order');
      expect(read('test/features/order/order_provider_test.dart'),
          contains('class _FakeOrderRemoteDataSource extends Fake implements OrderRemoteDataSource {'));

      // 数据源方法有额外参数时，Fake 无法照抄
      await run('datasource:cart');
      replace('lib/features/cart/providers/datasources/cart_remote_data_source.dart',
          'fetchList({required int page})', 'fetchList({required int page, int size = 20})');
      final changed = await run('page:cart');
      expect(changed.keys.where((path) => path.startsWith('test/')), isEmpty);
    });

    test('title keys are prefixed with the module, not just similar to it', () async {
      await run('page:medal on me', provider: false);
      expect(read('lib/l10n/app_en.arb'), contains('"meMedalTitle": "Medal"'));
    });

    test('regional ARB files get the title only when they are complete', () async {
      write('lib/l10n/app_en_GB.arb', '{\n  "@@locale": "en_GB"\n}\n');
      final changed = await run('page:order');
      expect(changed['lib/l10n/app_zh_Hant.arb'], contains('"orderTitle": "Order"'));
      expect(changed.keys, isNot(contains('lib/l10n/app_en_GB.arb')));
    });

    test('skips an empty ARB file', () async {
      write('lib/l10n/app_ja.arb', '');
      final changed = await run('page:order');
      expect(changed.keys, isNot(contains('lib/l10n/app_ja.arb')));
    });

    test('asks before overwriting and writes nothing when refused', () async {
      const page = '$orderDir/pages/order_page.dart';
      write(page, '// mine\n');
      expect(await run('page:order', confirm: (_) => false), isEmpty);
      expect(commands, isEmpty);
      await run('page:order', confirm: (_) => true);
      expect(read(page), contains('class OrderPage'));
    });
  });

  group('routes', () {
    const routes = '$orderDir/order_routes.dart';

    test('go to the module file when the project splits routes', () async {
      write('lib/features/me/me_routes.dart', '// 已按模块拆分\n');
      await run('page:order');
      expect(read(routes), contains('final List<RouteBase> orderRoutes = [\n  GoRoute(\n'));
      expect(read('lib/app/router/app_router.dart'), contains('      ...orderRoutes,\n    ],\n'));

      final changed = await run('page:order_detail on order', param: 'id');
      expect(changed.keys, contains(routes));
      expect(changed.keys, isNot(contains('lib/app/router/app_router.dart')));
      expect(read(routes), contains("import 'pages/order_detail_page.dart';"));
      expect(await run('page:order'), isEmpty);
    });

    test('are split once the router has about 30 of them', () async {
      final many = [for (var i = 0; i < 30; i++) "      GoRoute(path: '/x$i'),\n"].join();
      replace('lib/app/router/app_router.dart', '      GoRoute(\n        name: RouteNames.settings,',
          '$many      GoRoute(\n        name: RouteNames.settings,');
      await run('page:order');
      expect(file(routes).existsSync(), isTrue);
    });

    test('stay untouched when the router cannot be edited', () async {
      write('lib/app/router/app_router.dart', 'final router = buildRouter();\n');
      final changed = await run('page:order');
      expect(changed.keys, isNot(contains('lib/app/router/route_names.dart')));
      expect(changed.keys, contains('$orderDir/pages/order_page.dart'));
    });

    test('changing the parameter of a page explains how to change its route', () async {
      await run('page:order', provider: false);
      expect(
          await outputOf('page:order', param: 'id', provider: false),
          allOf(contains("orderPath 改为 '/order/:id'"),
              contains("OrderPage(id: state.pathParameters['id']!)")));
      await run('page:cart', provider: false, param: 'id');
      expect(await outputOf('page:cart', provider: false), contains("cartPath 改为 '/cart'"));
    });

    test('reject names and paths that are already used', () async {
      await rejects(() => run('page:me on settings'), cliError('RouteNames.me'));
      await run('page:order_coupon on order');
      await rejects(() => run('page:coupon on order'), cliError('/order/coupon'));
      await run('page:order', provider: false, param: 'id');
      // 只有参数名不同的路径
      replace('lib/app/router/route_names.dart', "static const orderPath = '/order/:id';",
          "static const orderPath = '/shop/:id';");
      await rejects(() => run('page:shop', provider: false, param: 'shop_id'), cliError('/shop/:id'));
    });

    test('import what a hand-written module file lacks', () async {
      write(routes, "import 'package:go_router/go_router.dart';\n\nfinal List<RouteBase> orderRoutes = [];\n");
      await run('page:order', provider: false);
      expect(
          read(routes),
          allOf(contains("import 'package:shop/app/router/route_names.dart';"),
              contains('    name: RouteNames.order,')));
    });

    test('a lost GoRoute is reported even if a similar page exists', () async {
      await run('page:order_detail on order', provider: false);
      await run('page:detail on cart', provider: false);
      final router = read('lib/app/router/app_router.dart');
      final start = router.indexOf('      GoRoute(\n        name: RouteNames.detail,');
      write('lib/app/router/app_router.dart',
          router.replaceRange(start, router.indexOf('      ),\n', start) + 9, ''));
      final output = <String>[];
      await runZoned(() => run('page:detail on cart', provider: false),
          zoneSpecification: ZoneSpecification(print: (_, __, ___, line) => output.add(line)));
      expect(output.join('\n'), contains('builder: (context, state) => const DetailPage(),'));
    });
  });

  test('provider options choose the notifier', () async {
    await run('provider:cart', global: true);
    final provider = read('lib/features/cart/providers/cart_provider.dart');
    expect(provider, contains('AsyncNotifierProvider<CartNotifier, CartState>(CartNotifier.new);'));
    expect(provider, contains('class CartNotifier extends AsyncNotifier<CartState> {'));

    final changed = await run('provider:filter on cart', global: true, sync: true);
    expect(changed.keys.where((path) => path.startsWith('lib/app')), isEmpty);
    expect(read('lib/features/cart/providers/filter_provider.dart'),
        contains('class FilterNotifier extends Notifier<FilterState> {'));
  });

  test('widget goes to shared, core or the module', () async {
    expect((await run('widget:price_text')).keys, ['lib/shared/widgets/price_text.dart']);
    expect((await run('widget:tag on shared')).keys, ['lib/shared/widgets/tag.dart']);
    expect((await run('widget:app_tag on core')).keys, ['lib/core/widgets/app_tag.dart']);
    expect((await run('view:order_card on order')).keys, ['$orderDir/widgets/order_card.dart']);
  });

  test('datasource has list and detail, --local uses the settings store', () async {
    await run('datasource:order');
    expect(read(remote), allOf(contains('fetchList('), contains('fetchDetail(String id)')));
    expect(commands, ['build_runner']);

    final changed = await run('datasource:order on order', local: true);
    expect(
        changed.keys,
        unorderedEquals([
          '$orderDir/providers/datasources/order_local_data_source.dart',
          dependencies,
          'lib/core/storage/storage_keys.dart',
        ]));
    expect(read('lib/core/storage/storage_keys.dart'), contains("static const order = 'order';"));
    expect(read(dependencies), contains('OrderLocalDataSource(ref.watch(preferencesProvider)),'));
    expect(await run('datasource:order on order', local: true), isEmpty);
  });

  test('repository forwards the public methods of the data source', () async {
    await run('page:order');
    await run('repository:order');
    final repository = read('$orderDir/providers/repositories/order_repository.dart');
    expect(repository, contains('abstract interface class OrderRepository {'));
    expect(repository, contains('class ApiOrderRepository implements OrderRepository {'));
    expect(repository, contains('fetchList({required int page}) =>'));
    expect(repository, isNot(contains('fetchDetail')));
    expect(read(dependencies),
        contains('ApiOrderRepository(ref.watch(orderRemoteDataSourceProvider)),'));
    expect(await run('repository:order'), isEmpty);
  });

  test('repository forwards any parameter list', () async {
    await run('datasource:order');
    replace(remote, '  final ApiClient _client;\n', '''
  final ApiClient _client;

  Future<void> export({String separator = ',', int page = 1}) async {}

  Future<void> upload(File file, void onProgress(int sent), [CancelToken? token]) async {}

  Future<void> search({
    String sort = 'created_at,desc', // 排序
  }) async {}
''');
    write(remote, "import 'dart:io';\n\nimport 'package:dio/dio.dart';\n${read(remote)}");
    await run('repository:order');
    final repository = read('$orderDir/providers/repositories/order_repository.dart');
    expect(repository, contains("  Future<void> export({String separator = ',', int page = 1});"));
    expect(repository, contains('_remote.export(separator: separator, page: page);'));
    expect(repository, contains('_remote.upload(file, onProgress, token);'));
    expect(repository, contains("  Future<void> search({ String sort = 'created_at,desc', });"));
    expect(repository, startsWith("import 'dart:io';\n\nimport 'package:dio/dio.dart';\n"));
  });

  test('uses an existing provider of the data source, whatever its name', () async {
    await run('datasource:order');
    replace(dependencies, 'orderRemoteDataSourceProvider', 'orderSourceProvider');
    await run('repository:order');
    expect(read(dependencies), contains('ApiOrderRepository(ref.watch(orderSourceProvider))'));
    expect(read(dependencies), isNot(contains('orderRemoteDataSourceProvider')));
  });

  test('adds the missing provider of an existing data source', () async {
    await run('datasource:order');
    File(p.join(temp.path, dependencies)).deleteSync();
    await run('repository:order');
    expect(read(dependencies), contains('ApiOrderRepository(ref.watch(orderRemoteDataSourceProvider))'));
    expect(read(dependencies), contains('OrderRemoteDataSource(ref.watch(apiClientProvider))'));
  });

  test('does not guess how to create a data source with more parameters', () async {
    await run('datasource:order');
    replace(remote, 'OrderRemoteDataSource(this._client);',
        'OrderRemoteDataSource(this._client, {required this.female});\n\n  final bool female;');
    final provider = read(dependencies);
    File(p.join(temp.path, dependencies)).deleteSync();
    for (final command in ['repository:order', 'page:order']) {
      await rejects(() => run(command), cliError('构造参数'));
    }

    write(
        dependencies,
        provider.replaceFirst('(ref) => OrderRemoteDataSource(ref.watch(apiClientProvider)),',
            '(ref) => OrderRemoteDataSource(ref.watch(apiClientProvider), female: true),'));
    await run('page:order');
    // 数据源还依赖其他 Provider 时，只替换 Dio 不够
    expect(read('test/features/order/order_provider_test.dart'),
        contains('implements OrderRemoteDataSource'));
  });

  test('new data source and repository methods are added to hand-written fakes', () async {
    await run('datasource:order');
    await run('repository:order');
    replace('$orderDir/providers/repositories/order_repository.dart', 'class ApiOrderRepository', '''
class LocalOrderRepository implements OrderRepository {}

class ApiOrderRepository''');
    write('test/fakes.dart', '''
import 'package:shop/features/order/providers/datasources/order_remote_data_source.dart';

class FakeSource implements OrderRemoteDataSource {}
''');
    final output = await outputOf('page:order_log on order');
    expect(read('test/fakes.dart'), contains('fetchLogList({required int page}) async =>'));
    // lib 中的实现提示手动添加
    expect(output, contains('在 class LocalOrderRepository 中添加'));
    const repository = '$orderDir/providers/repositories/order_repository.dart';
    expect(read(repository), contains('_remote.fetchLogList(page: page)'));

    // 没有处理时再次执行仍会提示，不报“已是最新”；处理后不再提示
    final again = await outputOf('page:order_log on order');
    expect(again, contains('在 class LocalOrderRepository 中添加'));
    expect(again, isNot(contains('已是最新')));
    replace(repository, 'class LocalOrderRepository implements OrderRepository {}', '''
class LocalOrderRepository implements OrderRepository {
  @override
  Future<List<Map<String, dynamic>>> fetchLogList({required int page}) async => const [];
}''');
    expect(await outputOf('page:order_log on order'), contains('已是最新'));

    // 数据源中已有的方法同样处理；可能由父类实现的不处理
    write('test/fakes.dart', '''
import 'package:shop/features/order/providers/datasources/order_remote_data_source.dart';

class FakeSource implements OrderRemoteDataSource {}

class InheritedSource extends FakeSource implements OrderRemoteDataSource {}
''');
    expect((await run('page:order_log on order')).keys, ['test/fakes.dart']);
    expect('fetchLogList('.allMatches(read('test/fakes.dart')), hasLength(1));
  });

  test('files that import single model files do not get the index as well', () async {
    writeModels('$_orderModel\nclass OrderInfo {\n'
        '  factory OrderInfo.fromJson(Map<String, dynamic> json) => throw 0;\n}\n');
    await run('datasource:order');
    await run('repository:order');
    const remote = '$orderDir/providers/datasources/order_remote_data_source.dart';
    const repository = '$orderDir/providers/repositories/order_repository.dart';
    replace(repository, 'core/models/index.dart', 'core/models/order_models.dart');
    replace(remote, "import 'package:shop/core/models/index.dart';", '''
import 'package:shop/core/models/api_response_parsers.dart';
import 'package:shop/core/models/order_models.dart';''');
    write('test/fakes.dart', '''
import 'package:shop/core/models/message_models.dart';
import 'package:shop/features/order/providers/datasources/order_remote_data_source.dart';

class FakeSource implements OrderRemoteDataSource {}
''');

    Set<String> modelImports(String path) => {
          for (final m in RegExp(r"^import '.*core/models/(\w+)\.dart';", multiLine: true)
              .allMatches(read(path)))
            m[1]!,
        };
    await run('page:order_info on order', param: 'code', confirm: (_) => true);
    expect(modelImports(repository), {'order_models'});
    expect(modelImports(remote), {'api_response_parsers', 'order_models', 'api_request_models'});
    expect(modelImports('test/fakes.dart'), {'message_models', 'order_models'});

    // part 不能单独导入
    write('lib/core/models/order_models.dart',
        "part 'order_line.dart';\n\n${read('lib/core/models/order_models.dart')}");
    write('lib/core/models/order_line.dart', "part of 'order_models.dart';\n\n"
        'class OrderLine {\n  factory OrderLine.fromJson(Map<String, dynamic> json) => throw 0;\n}\n');
    replace('test/fakes.dart', "import 'package:shop/core/models/order_models.dart';\n", '');
    await run('page:order_line on order', param: 'code', confirm: (_) => true);
    expect(modelImports(repository), {'order_models'});
    expect(modelImports('test/fakes.dart'), {'message_models', 'index'});
  });

  test('uses the fields of an existing request model', () async {
    write('lib/core/models/api_request_models.dart', '''
class ApiRequestIdModel {
  const ApiRequestIdModel({required this.v_id_v});

  final int v_id_v;

  Map<String, dynamic> toJson() => {'v_id_v': v_id_v};
}
''');
    await run('page:order_detail on order', param: 'id');
    expect(read(remote), contains('ApiRequestIdModel(v_id_v: int.parse(id)).toJson()'));
    expect(read('test/features/order/order_detail_provider_test.dart'),
        contains('adapter.requests.single.values, [1]'));
  });

  test('only uses parsers with the expected parameters', () async {
    replace('lib/core/models/api_response_parsers.dart', 'parseList<T>(', 'parseList<T>(String key, ');
    await run('page:order');
    expect(read(remote), contains('(raw as List).cast<Map<String, dynamic>>()'));
  });

  test('follows an autoDispose data source provider', () async {
    await run('datasource:order');
    replace(dependencies, 'Provider<OrderRemoteDataSource>', 'Provider.autoDispose<OrderRemoteDataSource>');
    await rejects(() => run('provider:order', global: true), cliError('--global'));
    await run('repository:order');
    expect(read(dependencies), contains('= Provider.autoDispose<OrderRepository>('));
    await run('page:order');
  });

  test('fakes the data source when its method is hand-written', () async {
    await run('datasource:order');
    replace(remote, 'OrderApi.list', "'/v2/orders'");
    await run('page:order');
    expect(read('test/features/order/order_provider_test.dart'),
        contains('implements OrderRemoteDataSource'));
  });

  test('a repository with its own implementation is left to the user', () async {
    write('$orderDir/providers/repositories/order_repository.dart',
        'abstract interface class OrderRepository {}\n\nclass OrderRepositoryImpl implements OrderRepository {}\n');
    await run('repository:order');
    expect(read(dependencies), isNot(contains('OrderRepository')));
  });

  test('repository needs a remote data source', () async {
    await run('datasource:draft on order', local: true);
    await rejects(() => run('repository:draft on order'), cliError('create datasource:draft on order'));
  });

  test('index files keep their style and always export the request models', () async {
    write('lib/core/api/index.dart', "library;\n\nexport 'package:shop/core/api/user_api.dart';\n");
    expect((await run('api:user')).keys, ['lib/core/api/user_api.dart']);

    replace('lib/core/models/index.dart', "export 'api_request_models.dart';\n", '');
    await run('page:order');
    expect(read('lib/core/models/index.dart'), contains("export 'api_request_models.dart';"));
  });

  test('request keys follow a hand-written toJson', () async {
    write('lib/core/models/api_request_models.dart', '''
class ApiRequestPagePageSizeModel {
  const ApiRequestPagePageSizeModel({required this.page, required this.pageSize});

  final int page;
  final int pageSize;

  Map<String, dynamic> toJson() => {'page': page, 'page_size': pageSize};
}
''');
    await run('page:order_detail on order', param: 'order_id');
    expect(commands, ['gen-l10n']);
    expect(read('lib/core/models/api_request_models.dart'), contains("'order_id': orderId,"));
  });

  test('a hand-written toJson converts nested request models', () {
    const point = 'ApiRequestLatModel';
    final code = renderRequestModel(
        'ApiRequestX',
        const [
          RequestField('from', point),
          RequestField('to', point, optional: true),
          RequestField('stops', 'List<$point>'),
          RequestField('legs', 'List<List<$point>>', optional: true),
          RequestField('ids', 'List<int>'),
        ],
        generated: false);
    expect(code, contains('''
        'from': from.toJson(),
        if (to != null) 'to': to?.toJson(),
        'stops': stops.map((e) => e.toJson()).toList(),
        if (legs != null) 'legs': legs?.map((e) => e.map((e) => e.toJson()).toList()).toList(),
        'ids': ids,
'''
        .replaceAll('        ', '    ')));
  });

  test('api only creates the paths', () async {
    expect((await run('api:order')).keys,
        unorderedEquals(['lib/core/api/order_api.dart', 'lib/core/api/index.dart']));
    replace('lib/core/api/order_api.dart', "'/order/list'", "'/v2/orders'");
    expect(await run('api:order'), isEmpty);
    await run('page:order');
    expect(read('lib/core/api/order_api.dart'), contains("'/v2/orders'"));
  });

  test('Riverpod 3 only supports the commands that do not generate notifiers', () async {
    write('pubspec.lock', 'packages:\n  flutter_riverpod:\n    version: "3.1.0"\n');
    await rejects(() => run('page:order'), cliError('3.1.0'));
    await rejects(() => run('provider:order'), cliError('3.1.0'));
    await run('page:order', provider: false);
    await run('datasource:order');
    await run('widget:order_card on order');
  });

  test('names starting with a digit after the module prefix stay valid', () async {
    await run('page:order_2 on order');
    expect(read('lib/core/api/order_api.dart'), contains('String order2List ='));
    expect(read(remote), contains('fetchOrder2List('));
  });

  test('rejects a provider that another module already declares', () async {
    await rejects(() => run('provider:home on order'), cliError('order_home'));
    await rejects(() => run('provider:auth_session on order'), cliError('auth_session_provider.dart'));
  });

  test('rejects invalid names, options and arguments', () async {
    await rejects(() => run('page:Order'), isA<FormatException>());
    await rejects(() => run('page:order extra'), isA<FormatException>());
    await rejects(() => run('cubit:order'), formatError('cubit'));
    await rejects(() => run('page:order with a.json'), formatError('with'));
    await rejects(() => run('page:order', global: true), formatError('--global'));
    await rejects(() => run('page:order', local: true), formatError('--local'));
    await rejects(() => run('widget:order', param: 'id'), formatError('--param'));
    await rejects(() => run('repository:order', sync: true), formatError('--sync'));
    await rejects(() => run('provider:order', provider: false), formatError('--no-provider'));
    await rejects(() => run('page:order', provider: false, sync: true), formatError('--no-provider'));
    await rejects(() => run('api:order on cart'), formatError('on'));
    for (final param in ['key', 'class', 'state', 'response', 'build', '1st', '--sync', 'a-b']) {
      await rejects(() => run('page:order_detail on order', param: param), isA<FormatException>());
    }
    // 与 Flutter 的类重名，或占用组装依赖的文件
    await rejects(() => run('page:state on order'), isA<FormatException>());
    await rejects(() => run('widget:text'), isA<FormatException>());
    await rejects(() => run('provider:order_repository on order'), formatError('create repository'));
  });

  test('is limited to Riverpod projects', () {
    write('pubspec.yaml', 'name: shop\ndependencies:\n  get: any\n');
    expect(() => FlutterProject.require(temp, {ProjectType.riverpod}), throwsA(isA<CliException>()));
  });
}
