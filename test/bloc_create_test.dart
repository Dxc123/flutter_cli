import 'dart:io';

import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_bloc/create_feature.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/template_renderer.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:cli/utils/cli_confirm.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Bloc 项目的 create page / cubit / bloc / widget / repository / api。
void main() {
  late Directory temp;

  File file(String path) => File(p.join(temp.path, path));
  String read(String path) => file(path).readAsStringSync();
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  void replace(String path, String from, String to) {
    expect(read(path), contains(from));
    write(path, read(path).replaceAll(from, to));
  }

  Map<String, String> snapshot() => {
        for (final f in temp.listSync(recursive: true).whereType<File>())
          p.posix.joinAll(p.split(p.relative(f.path, from: temp.path))): f.readAsStringSync(),
      };

  /// 执行命令并返回新增或改动的文件；默认不允许出现确认提示。
  Map<String, String> run(List<String> words, {bool bloc = false, Confirm? confirm}) {
    final before = snapshot();
    final ok = runBlocCreate(
      FlutterProject.require(temp, {ProjectType.bloc}),
      CommandArgs.parse(words),
      bloc: bloc,
      confirm: confirm ?? (message) => fail('unexpected confirmation: $message'),
    );
    expect(ok, isTrue);
    final changed = {
      for (final MapEntry(:key, :value) in snapshot().entries)
        if (before[key] != value) key: value,
    };
    for (final MapEntry(:key, :value) in changed.entries) {
      expect(value, isNot(contains('{{')), reason: key);
    }
    return changed;
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync('bloc_create_test_');
    renderTemplates(projectTemplates['bloc']!, projectName: 'shop', db: false).forEach(write);
    write(
        'pubspec.yaml',
        'name: shop\ndependencies:\n  flutter_bloc: any\n  equatable: any\n  get_it: any\n'
            '  go_router: any\ndev_dependencies:\n  bloc_test: any\n');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  group('page', () {
    test('creates a Cubit page and wires routes, router and get_it', () {
      final changed = run(['page:order']);
      expect(changed.keys, unorderedEquals([
        'lib/features/order/presentation/cubit/order_cubit.dart',
        'lib/features/order/presentation/cubit/order_state.dart',
        'lib/features/order/presentation/pages/order_page.dart',
        'lib/features/order/repository/order_repository.dart',
        'test/features/order/presentation/cubit/order_cubit_test.dart',
        'lib/app/di.dart',
        'lib/app/router/routes.dart',
        'lib/app/router/app_router.dart',
      ]));

      final cubit = read('lib/features/order/presentation/cubit/order_cubit.dart');
      expect(cubit, contains("import 'package:shop/api/api_exception.dart';"));
      expect(cubit, contains("import '../../repository/order_repository.dart';"));
      expect(cubit, contains('await _repository.loadOrder();\n      if (isClosed) return;'));
      expect(read('lib/features/order/presentation/cubit/order_state.dart'),
          contains('  OrderState copyWith({OrderStatus? status, ApiException? Function()? error}) =>'));
      expect(
          read('lib/features/order/repository/order_repository.dart'),
          endsWith('class OrderRepository {\n  /// 加载 order 的数据：在此调用 api 层\n'
              '  Future<void> loadOrder() async {}\n}\n'));

      expect(
          read('lib/app/router/routes.dart'),
          endsWith("  static const profile = '/profile';\n  static const order = '/order';\n}\n"));
      final router = read('lib/app/router/app_router.dart');
      expect(
          router,
          contains('      GoRoute(\n'
              '        path: Routes.order,\n'
              '        builder: (context, state) => BlocProvider(\n'
              '          create: (_) => OrderCubit(getIt())..load(),\n'
              '          child: const OrderPage(),\n'
              '        ),\n'
              '      ),\n'
              '    ],\n'
              '  );\n'));
      expect(
          router,
          contains("import 'package:shop/features/order/presentation/cubit/order_cubit.dart';\n"
              "import 'package:shop/features/order/presentation/pages/order_page.dart';\n"
              "import 'package:shop/features/profile/"));
      // 已有的相对导入不重复添加
      expect(router, isNot(contains('package:shop/app/')));

      final di = read('lib/app/di.dart');
      expect(di, contains("import 'package:shop/features/order/repository/order_repository.dart';"));
      expect(di, contains('..registerLazySingleton<OrderRepository>(() => OrderRepository())\n'));
    });

    test('page uses the shared widgets and localized errors', () {
      run(['page:order']);
      final page = read('lib/features/order/presentation/pages/order_page.dart');
      expect(
          page,
          startsWith("import 'package:flutter/material.dart';\n"
              "import 'package:flutter_bloc/flutter_bloc.dart';\n\n"
              "import 'package:shop/api/api_exception.dart';\n"
              "import 'package:shop/core/utils/extensions/context_extensions.dart';\n"
              "import 'package:shop/core/widgets/error_view.dart';\n"
              "import 'package:shop/core/widgets/loading_view.dart';\n"
              "import '../cubit/order_cubit.dart';\n\nclass OrderPage"));
      expect(page, contains('OrderStatus.initial || OrderStatus.loading => const LoadingView(),'));
      expect(
          page,
          contains('          OrderStatus.failure => ErrorView(\n'
              '              message: state.error?.localizedMessage(context.l10n) ?? '
              'context.l10n.errorUnknown,\n'
              '              onRetry: context.read<OrderCubit>().load,\n'
              '            ),\n'));
    });

    test('page falls back to plain widgets when the project has none', () {
      for (final path in [
        'lib/core/widgets/loading_view.dart',
        'lib/core/widgets/error_view.dart',
        'lib/core/utils/extensions/context_extensions.dart',
      ]) {
        file(path).deleteSync();
      }
      run(['page:order']);
      final page = read('lib/features/order/presentation/pages/order_page.dart');
      expect(page, isNot(contains('package:shop/')));
      expect(page, contains('const Center(child: CircularProgressIndicator())'));
      expect(page, contains("label: Text(state.error?.message ?? ''),"));
      expect(page, contains('onPressed: context.read<OrderCubit>().load,'));
    });

    test('creates a Bloc page inside another module', () {
      final changed = run(['page:user_detail', 'on', 'user'], bloc: true);
      const dir = 'lib/features/user/presentation';
      expect(
          changed.keys,
          containsAll([
            '$dir/bloc/user_detail_bloc.dart',
            '$dir/bloc/user_detail_event.dart',
            '$dir/bloc/user_detail_state.dart',
            '$dir/pages/user_detail_page.dart',
            'lib/features/user/repository/user_repository.dart',
          ]));
      expect(changed.keys, isNot(contains(contains('/cubit/'))));
      expect(changed['$dir/bloc/user_detail_event.dart'], startsWith("part of 'user_detail_bloc.dart';"));
      expect(changed['$dir/bloc/user_detail_event.dart'],
          contains('final class UserDetailStarted extends UserDetailEvent'));
      expect(changed['$dir/bloc/user_detail_bloc.dart'], contains('final UserRepository _repository;'));
      expect(changed['$dir/pages/user_detail_page.dart'],
          contains('onRetry: () => context.read<UserDetailBloc>().add(const UserDetailStarted()),'));
      expect(changed['lib/app/router/routes.dart'],
          contains("static const userDetail = '/user/detail';"));
      expect(changed['lib/app/router/app_router.dart'],
          contains('UserDetailBloc(getIt())..add(const UserDetailStarted()),'));
      final test = changed['test/features/user/presentation/bloc/user_detail_bloc_test.dart']!;
      expect(test, contains('blocTest<UserDetailBloc, UserDetailState>('));
      expect(test, contains('act: (bloc) => bloc.add(const UserDetailStarted()),'));
    });

    test('route paths are kebab-case and drop the repeated module prefix only', () {
      run(['page:order_item']);
      run(['page:refund_reason_list', 'on', 'order_item']);
      run(['page:order_item_edit', 'on', 'order_item']);
      final routes = read('lib/app/router/routes.dart');
      expect(routes, contains("static const orderItem = '/order-item';"));
      expect(routes, contains("static const refundReasonList = '/order-item/refund-reason-list';"));
      expect(routes, contains("static const orderItemEdit = '/order-item/edit';"));
    });

    test('a second page reuses the module repository and its registration', () {
      run(['page:order']);
      final changed = run(['page:order_detail', 'on', 'order']);
      expect(changed.keys, isNot(contains('lib/app/di.dart')));
      expect(
          read('lib/features/order/repository/order_repository.dart'),
          endsWith('  Future<void> loadOrder() async {}\n\n'
              '  /// 加载 order_detail 的数据：在此调用 api 层\n'
              '  Future<void> loadOrderDetail() async {}\n}\n'));
      expect('registerLazySingleton<OrderRepository>'.allMatches(read('lib/app/di.dart')),
          hasLength(1));
    });

    test('extends an existing repository and the fakes implementing it', () {
      write('test/support/mock_auth_repository.dart',
          'class MockAuthRepository extends Mock implements AuthRepository {}\n');
      final changed = run(['page:auth_code', 'on', 'auth']);
      expect(changed['lib/features/auth/repository/auth_repository.dart'],
          contains('Future<void> loadAuthCode() async {}'));
      expect(changed['test/support/fake_auth_repository.dart'],
          endsWith('\n\n  @override\n  Future<void> loadAuthCode() async {}\n}\n'));
      expect(changed.keys, isNot(contains('test/support/mock_auth_repository.dart')));
    });

    test('running twice changes nothing', () {
      run(['page:order']);
      expect(run(['page:order']), isEmpty);
    });

    test('asks before overwriting and writes nothing when refused', () {
      run(['page:order']);
      replace('lib/features/order/presentation/pages/order_page.dart', "Text('Order')", "Text('订单')");
      replace('lib/features/order/repository/order_repository.dart', 'loadOrder', 'fetchAll');

      var asked = 0;
      expect(run(['page:order'], confirm: (_) => ++asked < 0), isEmpty);
      expect(asked, 1);

      final changed = run(['page:order'], confirm: (_) => true);
      expect(
          changed.keys,
          unorderedEquals([
            'lib/features/order/presentation/pages/order_page.dart',
            'lib/features/order/repository/order_repository.dart',
          ]));
      expect(changed['lib/features/order/repository/order_repository.dart'], contains('fetchAll'));
    });

    test('follows the instance name, imports and constant style of the project', () {
      replace('lib/app/di.dart', 'getIt', 'sl');
      replace('lib/app/router/app_router.dart', 'getIt', 'sl');
      replace('lib/app/router/app_router.dart', "'../di.dart'", "'package:shop/app/di.dart'");
      replace('lib/app/router/routes.dart', 'static const ', 'static const String ');
      run(['page:order']);
      final router = read('lib/app/router/app_router.dart');
      expect(router, contains('OrderCubit(sl())..load()'));
      expect('di.dart'.allMatches(router), hasLength(1));
      expect(read('lib/app/router/routes.dart'), contains("static const String order = '/order';"));
    });

    test('leaves routes and router alone when either cannot be edited', () {
      replace('lib/app/router/routes.dart', 'class Routes', 'class AppRoutes');
      late Map<String, String> changed;
      expect(
          () => changed = run(['page:order']),
          prints(allOf(
            contains("static const order = '/order';"),
            contains('OrderCubit(getIt())..load()'),
            contains("import 'package:shop/features/order/presentation/pages/order_page.dart';"),
          )));
      expect(changed.keys, contains('lib/features/order/presentation/pages/order_page.dart'));
      expect(changed.keys, isNot(contains(startsWith('lib/app/router/'))));
      expect(changed.keys, contains('lib/app/di.dart'));

      replace('lib/app/router/routes.dart', 'class AppRoutes', 'class Routes');
      replace('lib/app/router/app_router.dart', 'GoRouter(', 'createRouter(');
      expect(() => changed = run(['page:cart']), prints(contains("static const cart = '/cart';")));
      expect(changed.keys, isNot(contains(startsWith('lib/app/router/'))));
    });

    test('prints the registration when di.dart cannot be edited', () {
      write('lib/app/di.dart', 'void configureDependencies() {}\n');
      late Map<String, String> changed;
      expect(
          () => changed = run(['page:order']),
          prints(allOf(
            contains('getIt.registerLazySingleton<OrderRepository>(() => OrderRepository());'),
            contains('path: Routes.order,'),
          )));
      expect(changed.keys, isNot(contains(startsWith('lib/app/'))));
    });

    test('shows how to provide the Cubit when an existing route does not', () {
      expect(() => run(['page:profile'], confirm: (_) => true),
          prints(contains('ProfileCubit(getIt())..load()')));
      expect(read('lib/app/router/app_router.dart'), isNot(contains('ProfileCubit')));
    });

    test('rejects conflicting names without writing anything', () {
      final before = snapshot();
      expect(
          () => run(['page:home', 'on', 'order']),
          throwsA(isA<CliException>()
              .having((e) => e.message, 'message', contains('order_home'))));
      expect(() => run(['page:new', 'on', 'order']), throwsFormatException);
      expect(() => run(['page:auth'], bloc: false), throwsA(isA<CliException>()));
      expect(snapshot(), before);
    });

    test('rejects names that collide with Flutter classes', () {
      final before = snapshot();
      for (final words in [
        ['page:form'],
        ['page:connection'],
        ['cubit:animation'],
        ['page:license'],
        ['widget:placeholder'],
      ]) {
        expect(() => run(words), throwsFormatException, reason: '$words');
      }
      expect(snapshot(), before);
    });

    test('rejects a route path that is already used and warns about parameters', () {
      run(['page:order_detail', 'on', 'order']);
      expect(
          () => run(['page:detail', 'on', 'order']),
          throwsA(isA<CliException>()
              .having((e) => e.message, 'message', contains('Routes.orderDetail'))));

      replace('lib/app/router/routes.dart', "home = '/home'", "home = '/home/:id'");
      expect(() => run(['page:settings', 'on', 'home']), prints(contains('/home/:id')));
    });

    test('rejects a repository class that another module already registered', () {
      run(['repository:refund', 'on', 'order']);
      final before = snapshot();
      expect(
          () => run(['page:refund']),
          throwsA(isA<CliException>().having((e) => e.message, 'message',
              contains('lib/features/order/repository/refund_repository.dart'))));
      expect(snapshot(), before);
    });

    test('finds a same-named class behind an export', () {
      write('lib/features/legacy/order_repository.dart', 'class OrderRepository {}\n');
      write('lib/features/legacy/index.dart', "export 'order_repository.dart';\nexport 'index.dart';\n");
      write('lib/app/di.dart', "import '../features/legacy/index.dart';\n${read('lib/app/di.dart')}");
      final before = snapshot();
      expect(
          () => run(['page:order']),
          throwsA(isA<CliException>()
              .having((e) => e.message, 'message', contains('legacy/order_repository.dart'))));
      expect(snapshot(), before);
    });

    test('updates fakes in integration_test', () {
      run(['page:order']);
      write('integration_test/fake.dart',
          'class FakeOrderRepository implements OrderRepository {}\n');
      run(['page:order_detail', 'on', 'order']);
      expect(read('integration_test/fake.dart'), contains('Future<void> loadOrderDetail() async {}'));
    });

    test('rejects a load method with another signature', () {
      write('lib/features/order/repository/order_repository.dart',
          'class OrderRepository {\n  Future<int> loadOrder(String id) async => 1;\n}\n');
      final before = snapshot();
      expect(
          () => run(['page:order']),
          throwsA(isA<CliException>().having(
              (e) => e.message, 'message', contains('Future<int> loadOrder(String id)'))));
      expect(snapshot(), before);
    });

    test('leaves abstract repositories and implementers in lib to the user', () {
      const path = 'lib/features/order/repository/order_repository.dart';
      write(path, 'abstract class OrderRepository {}\n');
      late Map<String, String> changed;
      expect(() => changed = run(['page:order']), prints(contains('Future<void> loadOrder() async')));
      expect(changed.keys, isNot(contains(path)));

      write('lib/features/user/repository/user_repository.dart', 'class UserRepository {}\n');
      const cached = 'class CachedUserRepository implements UserRepository {}\n';
      write('lib/features/user/repository/cached.dart', cached);
      expect(() => run(['page:user']), prints(contains('在 class CachedUserRepository 中添加')));
      expect(read('lib/features/user/repository/cached.dart'), cached);
    });

    test('keeps a customised Cubit when its page is created later', () {
      run(['cubit:order']);
      const cubit = 'lib/features/order/presentation/cubit/order_cubit.dart';
      write(cubit, '${read(cubit)}\n// mine\n');
      final changed = run(['page:order']);
      expect(changed.keys, contains('lib/features/order/presentation/pages/order_page.dart'));
      expect(changed.keys, isNot(contains(cubit)));

      // load 增加可选参数、状态枚举带成员时页面仍能使用
      run(['cubit:coupon']);
      const coupon = 'lib/features/coupon/presentation/cubit';
      replace('$coupon/coupon_cubit.dart', 'load()', 'load({bool silent = false})');
      replace('$coupon/coupon_state.dart', 'success, failure }',
          'success, failure;\n\n  bool get isLoading => this == loading;\n}');
      expect(run(['page:coupon']).keys, isNot(contains(startsWith(coupon))));

      // 页面依赖的部分变了时，仍按重新生成处理（需要确认）
      run(['cubit:cart']);
      const state = 'lib/features/cart/presentation/cubit/cart_state.dart';
      replace(state, 'loading, success', 'loading, empty, success');
      var asked = 0;
      expect(run(['page:cart'], confirm: (_) => ++asked < 0), isEmpty);
      expect(asked, 1);

      // 少了页面用到的状态也一样
      run(['cubit:bill']);
      const bill = 'lib/features/bill/presentation/cubit/bill_state.dart';
      write(bill, read(bill).replaceAll('initial, loading', 'loading').replaceAll('.initial', '.loading'));
      expect(run(['page:bill'], confirm: (_) => ++asked < 0), isEmpty);
      expect(asked, 2);
    });

    test('rejects names the router already imports from another module', () {
      final before = snapshot();
      for (final (words, name) in [
        (['page:auth', 'on', 'user'], 'AuthState'),
        (['page:login', 'on', 'user'], 'LoginPage'),
      ]) {
        expect(
            () => run(words),
            throwsA(isA<CliException>()
                .having((e) => e.message, 'message', contains('已有同名的 $name'))),
            reason: name);
      }
      expect(snapshot(), before);

      // 带前缀或用 hide 去掉的不冲突
      replace('lib/app/router/app_router.dart', "auth_bloc.dart';", "auth_bloc.dart' as auth;");
      expect(run(['page:auth', 'on', 'user']), isNotEmpty);
    });

    test('page names may be built-in identifiers', () {
      run(['page:library']);
      expect(read('lib/app/router/routes.dart'), contains("static const library = '/library';"));
      expect(() => run(['page:switch']), throwsFormatException);
    });

    test('registers a hand-written repository that is not in get_it yet', () {
      const path = 'lib/features/order/repository/order_repository.dart';
      const added = '..registerLazySingleton<OrderRepository>(() => OrderRepository())';
      write(path, 'class OrderRepository {}\n');
      expect(run(['page:order'])['lib/app/di.dart'],
          allOf(contains(added), contains("features/order/repository/order_repository.dart';")));

      final di = read('lib/app/di.dart').replaceFirst(added, '');
      write('lib/app/di.dart', di);
      expect(run(['repository:order'])['lib/app/di.dart'], contains(added));

      // 在其他文件中注册过，或由 injectable 注册
      write('lib/app/di.dart', di);
      write('lib/features/order/di.dart',
          'void register(GetIt sl) => sl.registerFactory<OrderRepository>(() => OrderRepository());\n');
      expect(run(['repository:order']), isEmpty);
      file('lib/features/order/di.dart').deleteSync();
      write(path, '@lazySingleton\n${read(path)}');
      expect(run(['repository:order']), isEmpty);

      // 不知道怎么创建时提示手动注册
      write(path, 'class OrderRepository {\n  OrderRepository(this.db);\n  final Object db;\n}\n');
      expect(() => run(['repository:order']), prints(contains('如果 OrderRepository 还没有注册到 get_it')));
      expect(read('lib/app/di.dart'), di);
    });

    test('skips the test when ApiException cannot be implemented', () {
      replace('lib/api/api_exception.dart', 'class ApiException', 'final class ApiException');
      late Map<String, String> changed;
      expect(() => changed = run(['page:order']), prints(contains('未生成 OrderCubit 的测试')));
      expect(changed.keys, isNot(contains(startsWith('test/'))));
    });

    test('requires ApiException', () {
      file('lib/api/api_exception.dart').deleteSync();
      for (final kind in ['page', 'cubit', 'bloc']) {
        expect(
            () => run(['$kind:order']),
            throwsA(isA<CliException>()
                .having((e) => e.message, 'message', contains('api_exception.dart'))));
      }
    });
  });

  group('cubit / bloc', () {
    test('create state management without a page or route and explain how to provide it', () {
      late Map<String, String> changed;
      expect(() => changed = run(['cubit:cart_badge', 'on', 'home']),
          prints(contains('CartBadgeCubit(getIt())..load()')));
      expect(
          changed.keys,
          unorderedEquals([
            'lib/features/home/presentation/cubit/cart_badge_cubit.dart',
            'lib/features/home/presentation/cubit/cart_badge_state.dart',
            'lib/features/home/repository/home_repository.dart',
            'test/features/home/presentation/cubit/cart_badge_cubit_test.dart',
          ]));
      expect(run(['bloc:chat']).keys,
          contains('lib/features/chat/presentation/bloc/chat_event.dart'));
    });

    test('skip the test file when the project does not use bloc_test', () {
      replace('pubspec.yaml', '  bloc_test: any\n', '  test: any\n');
      expect(run(['cubit:order']).keys, isNot(contains(startsWith('test/'))));
    });
  });

  test('widget goes to the module or to core/widgets', () {
    expect(run(['widget:order_card', 'on', 'order']).keys,
        ['lib/features/order/presentation/widgets/order_card.dart']);
    final changed = run(['view:price_text']);
    expect(changed.keys, ['lib/core/widgets/price_text.dart']);
    expect(changed.values.single, contains('class PriceText extends StatelessWidget {'));
  });

  group('api', () {
    test('uses the exported model, adds paths and registers the api', () {
      write('lib/models/order/order.dart',
          'class Order {\n  factory Order.fromJson(Map<String, dynamic> json) => Order();\n}\n');
      write('lib/models/models.dart', "${read('lib/models/models.dart')}export 'order/order.dart';\n");
      final changed = run(['api:order']);
      expect(
          changed.keys,
          unorderedEquals(
              ['lib/api/order_api.dart', 'lib/api/api_paths.dart', 'lib/app/di.dart']));
      // 与模板中的 user_api.dart 写法一致（模板多一个 getFriends）
      final expected = read('lib/api/user_api.dart')
          .replaceAll('User', 'Order')
          .replaceAll('ApiPaths.user', 'ApiPaths.order')
          .replaceAll('用户模块', 'order 模块');
      final api = changed['lib/api/order_api.dart']!;
      expect(expected, startsWith(api.substring(0, api.length - '}\n'.length)));
      expect(
          changed['lib/api/api_paths.dart'],
          endsWith("\n\n  /// order 列表（分页），GET\n  static const orderList = '/order/list';\n\n"
              "  /// order 详情，GET\n  static String orderDetail(String id) => '/order/\$id';\n}\n"));
      expect(changed['lib/app/di.dart'],
          contains('    ..registerLazySingleton<OrderApi>(() => OrderApi(getIt()))\n'));
      expect(run(['api:order']), isEmpty);
    });

    test('falls back to Map when there is no such model', () {
      final api = run(['api:order_item'])['lib/api/order_item_api.dart']!;
      expect(api, contains('Future<Map<String, dynamic>> getOrderItemDetail(String id)'));
      expect(api, contains('ApiPaths.orderItemDetail(id),'));
      expect(api, contains('parser: (json) => json as Map<String, dynamic>,'));
      expect(api, contains('(item) => item as Map<String, dynamic>,'));
      expect(read('lib/api/api_paths.dart'), contains("orderItemList = '/order-item/list';"));
    });

    test('keeps existing path constants and asks before replacing an api', () {
      expect(run(['api:user'], confirm: (_) => false), isEmpty);
      expect(run(['api:user'], confirm: (_) => true).keys, ['lib/api/user_api.dart']);
    });

    test('rejects path constants with another shape', () {
      replace('lib/api/api_paths.dart', 'abstract final class ApiPaths {',
          "abstract final class ApiPaths {\n  static const orderDetail = '/order/detail';");
      final before = snapshot();
      expect(
          () => run(['api:order']),
          throwsA(isA<CliException>()
              .having((e) => e.message, 'message', contains('static const orderDetail'))));
      expect(snapshot(), before);
    });

    test('requires ApiClient.get with a parser and PageData', () {
      final client = read('lib/api/api_client.dart');
      replace('lib/api/api_client.dart', 'parser', 'decode');
      expect(() => run(['api:order']), throwsA(isA<CliException>()));
      write('lib/api/api_client.dart', client);
      replace('lib/models/models.dart', "export 'common/page_data.dart';\n", '');
      expect(() => run(['api:order']), throwsA(isA<CliException>()));
    });
  });

  test('api accepts equivalent path helpers', () {
    for (final helper in [
      "@Deprecated('x') static String orderDetail(String id) => id;",
      "static String orderDetail(String id, {bool full = false}) => id;",
      "static String orderDetail(Object id, [int? page]) => '\$id';",
    ]) {
      final paths = read('lib/api/api_paths.dart');
      write('lib/api/api_paths.dart',
          paths.replaceFirst(RegExp(r'class ApiPaths \{'), 'class ApiPaths {\n  $helper\n'));
      expect(run(['api:order']).keys, contains('lib/api/order_api.dart'), reason: helper);
      write('lib/api/api_paths.dart', paths);
      file('lib/api/order_api.dart').deleteSync();
    }
  });

  test('api accepts nested model barrels and default query parameters', () {
    write('lib/models/common/common.dart', "export 'base_response.dart';\nexport 'page_data.dart';\n");
    write('lib/models/models.dart',
        read('lib/models/models.dart').replaceAll(RegExp("export 'common/.*;"), "export 'common/common.dart';"));
    write('lib/api/api_client.dart', 'class ApiClient {\n  Future<T> get<T>(String path,\n'
        '      {Map<String, dynamic> queryParameters = const {}, required T Function(Object? json) parser}) =>\n'
        '      throw 1;\n}\n');
    expect(run(['api:order']).keys, contains('lib/api/order_api.dart'));
  });

  group('repository', () {
    test('lists the code that creates or extends a repository whose constructor changes', () {
      run(['page:order']);
      run(['api:order']);
      write('test/order_test.dart', 'final repository = OrderRepository();\n');
      write('lib/order_demo.dart', 'class DemoOrder extends OrderRepository {}\n');
      expect(
          () => run(['repository:order']),
          prints(allOf(contains('处理 test/order_test.dart'), contains('处理 lib/order_demo.dart'),
              isNot(contains('order_cubit_test.dart')))));
    });

    test('a local variable is not an injected field', () {
      run(['api:order']);
      const path = 'lib/features/order/repository/order_repository.dart';
      write(path, 'class OrderRepository {\n  void warmUp() {\n    final api = getIt<OrderApi>();\n  }\n}\n');
      final before = read(path);
      expect(() => run(['repository:order']), prints(contains('注入 OrderApi 后')));
      expect(read(path), before);
    });

    test('forwards the matching api with the same return types', () {
      final changed = run(['repository:user']);
      expect(
          changed['lib/features/user/repository/user_repository.dart'],
          "import 'package:shop/api/user_api.dart';\n"
          "import 'package:shop/models/models.dart';\n\n"
          '/// 调用 api，处理缓存与数据组合；Cubit / Bloc 不直接调用 api\n'
          'class UserRepository {\n'
          '  UserRepository(this._api);\n\n'
          '  final UserApi _api;\n\n'
          '  Future<User> fetchUserDetail(String id) => _api.getUserDetail(id);\n\n'
          '  Future<PageData<User>> fetchUserList({required int page}) => _api.getUserList(page);\n'
          '}\n');
      expect(changed['lib/app/di.dart'],
          contains('..registerLazySingleton<UserRepository>(() => UserRepository(getIt()))'));
    });

    test('is empty when there is no api', () {
      final changed = run(['repository:refund', 'on', 'order']);
      expect(changed['lib/features/order/repository/refund_repository.dart'],
          endsWith('class RefundRepository {}\n'));
      expect(changed['lib/app/di.dart'], contains('RefundRepository())'));
    });

    test('injects an api added later without losing the page methods', () {
      run(['page:order']);
      run(['api:order']);
      final changed = run(['repository:order']);
      final repository = changed['lib/features/order/repository/order_repository.dart']!;
      expect(
          repository,
          contains('class OrderRepository {\n  OrderRepository(this._api);\n\n'
              '  final OrderApi _api;\n\n  /// 加载 order 的数据'));
      expect(repository, contains('Future<void> loadOrder() async {}'));
      expect(repository, contains('=>\n      _api.getOrderList(page);'));
      expect(changed['lib/app/di.dart'],
          contains('<OrderRepository>(() => OrderRepository(getIt()))'));
      expect(run(['repository:order']), isEmpty);
    });

    test('updates the fakes and uses an api field that already exists', () {
      run(['page:order']);
      write('test/support/fake_order_repository.dart',
          "import 'package:shop/features/order/repository/order_repository.dart';\n\n"
          'class FakeOrderRepository implements OrderRepository {\n'
          '  @override\n  Future<void> loadOrder() async {}\n}\n');
      write('test/support/order.mocks.dart',
          'class MockOrderRepository extends _i1.Mock implements OrderRepository {}\n');
      run(['api:order']);
      final changed = run(['repository:order']);
      expect(
          changed['test/support/fake_order_repository.dart'],
          allOf(
              contains("import 'package:shop/models/models.dart';"),
              contains('fetchOrderList({required int page}) async => throw UnimplementedError();')));
      expect(changed.keys, isNot(contains('test/support/order.mocks.dart')));

      run(['api:cart']);
      write('lib/features/cart/repository/cart_repository.dart',
          "import 'package:shop/api/cart_api.dart';\n\n"
          'class CartRepository {\n  final _remote = getIt<CartApi>();\n}\n');
      final cart = run(['repository:cart'])['lib/features/cart/repository/cart_repository.dart']!;
      expect(cart, contains('=> _remote.getCartDetail(id);'));
      expect(cart, isNot(contains('this._api')));
    });

    test('does not guess when the existing repository has its own constructor', () {
      write('lib/features/user/repository/user_repository.dart',
          'class UserRepository {\n  UserRepository(this._cache);\n\n  final Object _cache;\n}\n');
      late Map<String, String> changed;
      expect(() => changed = run(['repository:user']),
          prints(contains('Future<User> fetchUserDetail(String id) => _api.getUserDetail(id);')));
      expect(changed, isEmpty);
    });
  });

  test('rejects unsupported kinds and arguments', () {
    for (final words in [
      ['controller:order'],
      ['page'],
      ['page:Order'],
      ['page:order', 'extra'],
      ['page:order', 'with', 'a.json'],
      ['page:order', 'from', 'https://example.com'],
      ['api:order', 'on', 'order'],
    ]) {
      expect(() => run(words), throwsFormatException, reason: '$words');
    }
    expect(() => run(['cubit:order'], bloc: true), throwsFormatException);
  });
}
