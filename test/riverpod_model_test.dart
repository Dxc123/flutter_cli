import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/template_renderer.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:cli/cli_riverpod/generate_model.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Riverpod 项目的 generate model / request。
void main() {
  const models = 'lib/core/models';
  const requests = '$models/api_request_models.dart';
  const authModels = '$models/auth_models.dart';
  const authEntity = '$models/api_auth_entity.dart';

  late Directory temp;
  final output = StringBuffer();

  File file(String path) => File(p.join(temp.path, path));
  String read(String path) => file(path).readAsStringSync();
  void write(String path, String content) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  void replace(String path, String from, String to) {
    expect(from.allMatches(read(path)), hasLength(1), reason: from);
    write(path, read(path).replaceFirst(from, to));
  }

  Map<String, String> snapshot() => {
        for (final f in temp.listSync(recursive: true).whereType<File>())
          if (!f.path.endsWith('.json'))
            p.posix.joinAll(p.split(p.relative(f.path, from: temp.path))): f.readAsStringSync(),
      };

  /// 用 [json] 执行 `generate [command]`，返回新增或改动的文件；默认不允许出现确认提示。
  Future<Map<String, String>> generate(
    String command,
    Object? json, {
    bool entity = true,
    bool Function(String)? confirm,
    Future<bool> Function()? runBuildRunner,
    bool result = true,
  }) async {
    final args = CommandArgs.parse([
      ...command.split(' '),
      if (!command.contains(' from ')) ...['with', file('sample.json').path],
    ]);
    write('sample.json', jsonEncode(json));
    final project = FlutterProject.require(temp, {ProjectType.riverpod});
    bool unexpected(String message) => fail('unexpected confirmation: $message');
    final before = snapshot();
    output.clear();
    final ok = await runZoned(
      () => args.kind == 'request'
          ? runGenerateRequest(project, args,
              confirm: confirm ?? unexpected, runBuildRunner: runBuildRunner)
          : runRiverpodGenerateModel(project, args,
              entity: entity,
              confirm: confirm ?? unexpected,
              fetch: (_) async => jsonEncode(json),
              runBuildRunner: runBuildRunner),
      zoneSpecification: ZoneSpecification(print: (_, __, ___, line) => output.writeln(line)),
    );
    expect(ok, result);
    return {
      for (final MapEntry(:key, :value) in snapshot().entries)
        if (before[key] != value) key: value,
    };
  }

  /// [run] 抛出说明中含 [message] 的 [CliException]，且不改动文件。
  Future<void> expectRejected(Future<Object?> Function() run, Object? message) async {
    final before = snapshot();
    await expectLater(
        run, throwsA(isA<CliException>().having((e) => e.message, 'message', message)));
    expect(snapshot(), before);
  }

  /// 业务模型的公开部分：构造函数和字段（不含注解）。
  List<String> publicApi(String source) => [
        for (final m in RegExp(r'^  const [\s\S]*?\}\);|^  final .*;', multiLine: true)
            .allMatches(source))
          m[0]!,
      ];

  setUp(() {
    temp = Directory.systemTemp.createTempSync('riverpod_model_test_');
    renderTemplates(projectTemplates['riverpod']!, projectName: 'shop', db: false).forEach(write);
    write(
        'pubspec.yaml',
        'name: shop\ndependencies:\n  flutter_riverpod: any\n  json_annotation: any\n'
            'dev_dependencies:\n  build_runner: any\n  json_serializable: any\n');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  const order = {
    'code': 0,
    'msg': 'success',
    'data': {
      'id': 1001,
      'order_no': 'A1',
      'user_id': '7',
      'amount': 12.5,
      'is_paid': 1,
      'isGift': true,
      'created_at': 1700000000,
      'paid_time': 1700000000000,
      'remark': null,
      'tags': ['a'],
      'address': {'city': 'x'},
      'goods_items': [
        {'id': 1, 'price': 1},
        {'id': 2, 'price': 1.5, 'name': 'x'},
      ],
      'groups': [
        [
          {'name': 'x'},
        ],
      ],
      'extra': <String, Object?>{},
    },
  };

  group('entity and model', () {
    test('follow the template layout', () async {
      final changed = await generate('model:order', order);
      expect(changed.keys, unorderedEquals([
        '$models/api_order_entity.dart',
        '$models/order_models.dart',
        '$models/index.dart',
      ]));
      final entity = changed['$models/api_order_entity.dart']!;
      expect(entity, startsWith(r'''
import 'package:json_annotation/json_annotation.dart';

part 'api_order_entity.g.dart';

/// 接口实体：结构与协议一一对应，字段全部可空
@JsonSerializable()
class ApiOrderEntity {
  const ApiOrderEntity({
    this.id,
    this.orderNo,
    this.userId,
    this.amount,
    this.isPaid,
    this.isGift,
    this.createdAt,
    this.paidTime,
    this.remark,
    this.tags,
    this.address,
    this.goodsItems,
    this.groups,
    this.extra,
  });

  factory ApiOrderEntity.fromJson(Map<String, dynamic> json) =>
      _$ApiOrderEntityFromJson(json);

  @JsonKey(fromJson: _idFromJson)
  final String? id;
  @JsonKey(name: 'order_no')
  final String? orderNo;
  @JsonKey(name: 'user_id', fromJson: _idFromJson)
  final String? userId;
  final double? amount;
  @JsonKey(name: 'is_paid')
  final int? isPaid;
  final bool? isGift;
  @JsonKey(name: 'created_at')
  final int? createdAt;
  @JsonKey(name: 'paid_time')
  final int? paidTime;
  final Object? remark;
  final List<String>? tags;
  final ApiAddressEntity? address;
  @JsonKey(name: 'goods_items')
  final List<ApiGoodsItemEntity>? goodsItems;
  final List<List<ApiGroupEntity>>? groups;
  final Map<String, dynamic>? extra;

  Map<String, dynamic> toJson() => _$ApiOrderEntityToJson(this);

  /// 后端可能返回 int 或 String
  static String? _idFromJson(Object? value) => value?.toString();
}

/// ApiOrderEntity 的嵌套模型
@JsonSerializable()
class ApiAddressEntity {
  const ApiAddressEntity({this.city});

  factory ApiAddressEntity.fromJson(Map<String, dynamic> json) =>
      _$ApiAddressEntityFromJson(json);

  final String? city;

  Map<String, dynamic> toJson() => _$ApiAddressEntityToJson(this);
}
'''));
      final model = changed['$models/order_models.dart']!;
      expect(model, startsWith('''
import 'api_order_entity.dart';

/// 业务模型：非空字段、有默认值
class Order {
  const Order({
    required this.id,
    this.orderNo = '',
    this.userId = '',
    this.amount = 0,
    this.isPaid = false,
    this.isGift = false,
    this.createdAt,
    this.paidTime,
    this.remark,
    this.tags = const [],
    this.address,
    this.goodsItems = const [],
    this.groups = const [],
    this.extra,
  });

  factory Order.fromEntity(ApiOrderEntity? entity) => Order(
        id: entity?.id ?? '',
        orderNo: entity?.orderNo ?? '',
        userId: entity?.userId ?? '',
        amount: entity?.amount ?? 0,
        isPaid: entity?.isPaid == 1,
        isGift: entity?.isGift ?? false,
        createdAt: _fromSeconds(entity?.createdAt),
        paidTime: _fromMillis(entity?.paidTime),
        remark: entity?.remark,
        tags: entity?.tags ?? const [],
        address: entity?.address == null
            ? null
            : Address.fromEntity(entity?.address),
        goodsItems:
            entity?.goodsItems?.map(GoodsItem.fromEntity).toList() ?? const [],
        groups:
            entity?.groups?.map((list) => list.map(Group.fromEntity).toList()).toList() ?? const [],
        extra: entity?.extra,
      );

  factory Order.fromJson(Map<String, dynamic> json) =>
      Order.fromEntity(ApiOrderEntity.fromJson(json));

  final String id;
  final String orderNo;
  final String userId;
  final double amount;
  final bool isPaid;
  final bool isGift;
  final DateTime? createdAt;
  final DateTime? paidTime;
  final Object? remark;
  final List<String> tags;
  final Address? address;
  final List<GoodsItem> goodsItems;
  final List<List<Group>> groups;
  final Map<String, dynamic>? extra;

  static DateTime? _fromSeconds(int? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value * 1000);

  static DateTime? _fromMillis(int? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value);
}

/// Order 的嵌套模型
class Address {
  const Address({this.city = ''});

  factory Address.fromEntity(ApiAddressEntity? entity) => Address(
        city: entity?.city ?? '',
      );

  factory Address.fromJson(Map<String, dynamic> json) =>
      Address.fromEntity(ApiAddressEntity.fromJson(json));

  final String city;
}
'''));
      expect(model, isNot(contains('JsonKey')));
      expect(
          changed['$models/index.dart'],
          stringContainsInOrder([
            "export 'api_envelope.dart';\nexport 'api_order_entity.dart';\n",
            "export 'message_models.dart';\nexport 'order_models.dart';\n",
          ]));
      expect(changed['$models/index.dart'], isNot(contains('.g.dart')));
      expect(output.toString(),
          allOf(contains('ApiResponse'), contains('dart run build_runner build')));
    });

    test('merge list elements and keep raw entity types', () async {
      final changed = await generate('model:shop', [
        {'price': 1, 'shop_id': 1, 'has_vip': 0, 'score': 1, 'gone': null},
        {'price': 1.5, 'shop_id': 'b', 'has_vip': 1, 'score': 'x', 'a\$b.c': 1, 'class': 1},
      ]);
      expect(
          changed['$models/api_shop_entity.dart'],
          stringContainsInOrder([
            'final double? price;',
            "@JsonKey(name: 'shop_id', fromJson: _idFromJson)\n  final String? shopId;",
            "@JsonKey(name: 'has_vip')\n  final int? hasVip;",
            'final Object? score;',
            'final Object? gone;',
            "@JsonKey(name: 'a\\\$b.c')\n  final int? aBC;",
            "@JsonKey(name: 'class')\n  final int? classValue;",
          ]));
      expect(changed['$models/shop_models.dart'], contains('        hasVip: entity?.hasVip == 1,\n'));
    });

    test('write every key when build.yaml renames fields', () async {
      write('build.yaml', 'json_serializable:\n  options:\n    field_rename: snake\n');
      for (final entity in [true, false]) {
        final name = entity ? 'a' : 'b';
        final changed = await generate('model:$name', {'nickName': 'x', 'id': 1}, entity: entity);
        expect(
            changed[entity ? '$models/api_a_entity.dart' : '$models/b_models.dart'],
            allOf(contains("@JsonKey(name: 'nickName')"),
                contains("@JsonKey(name: 'id', fromJson: _idFromJson)")));
      }
    });
  });

  group('--no-entity', () {
    test('parses JSON in the model itself', () async {
      final changed = await generate('model:order', {
        'id': 1,
        'order_no': 'A1',
        'is_paid': 1,
        'created_at': 1700000000,
        'paid_time': 1700000000000,
        'items': [
          {'price': 1.5},
        ],
      }, entity: false);
      expect(changed.keys, unorderedEquals(['$models/order_models.dart', '$models/index.dart']));
      expect(changed['$models/order_models.dart'], r'''
import 'package:json_annotation/json_annotation.dart';

part 'order_models.g.dart';

/// 业务模型：非空字段、有默认值
@JsonSerializable(createToJson: false)
class Order {
  const Order({
    required this.id,
    this.orderNo = '',
    this.isPaid = false,
    this.createdAt,
    this.paidTime,
    this.items = const [],
  });

  factory Order.fromJson(Map<String, dynamic> json) => _$OrderFromJson(json);

  @JsonKey(fromJson: _idFromJson)
  final String id;
  @JsonKey(name: 'order_no')
  final String orderNo;
  @JsonKey(name: 'is_paid', fromJson: _boolFromJson)
  final bool isPaid;
  @JsonKey(name: 'created_at', fromJson: _secondsFromJson)
  final DateTime? createdAt;
  @JsonKey(name: 'paid_time', fromJson: _millisFromJson)
  final DateTime? paidTime;
  final List<Item> items;

  /// 后端可能返回 int 或 String
  static String _idFromJson(Object? value) => value?.toString() ?? '';

  static bool _boolFromJson(Object? value) =>
      value == 1 || value == true || value == '1';

  static DateTime? _secondsFromJson(Object? value) {
    final seconds = value is num ? value.toInt() : int.tryParse('$value');
    return seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }

  static DateTime? _millisFromJson(Object? value) {
    final millis = value is num ? value.toInt() : int.tryParse('$value');
    return millis == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(millis);
  }
}

/// Order 的嵌套模型
@JsonSerializable(createToJson: false)
class Item {
  const Item({this.price = 0});

  factory Item.fromJson(Map<String, dynamic> json) => _$ItemFromJson(json);

  final double price;
}
''');
    });

    test('switching modes keeps the public fields and leaves no stale directives', () async {
      const path = '$models/order_models.dart';
      await generate('model:order', order);
      final layered = read(path);
      await generate('model:order', order, entity: false, confirm: (_) => true);
      final flat = read(path);
      expect(publicApi(flat), publicApi(layered));
      expect(
          flat,
          startsWith("import 'package:json_annotation/json_annotation.dart';\n\n"
              "part 'order_models.g.dart';\n\n/// 业务模型"));
      expect(output.toString(), contains('以前生成的 ApiOrderEntity、ApiAddressEntity'));

      // 实体没有变化，但仍要由 build_runner 删除 order_models.g.dart
      var built = false;
      await generate('model:order', order,
          confirm: (_) => true, runBuildRunner: () async => built = true);
      expect(read(path), layered);
      expect(built, isTrue);
    });

    test('names nested classes the same way in both modes', () async {
      // 模板中已有 ApiUserEntity，但没有 User
      const json = {'id': 1, 'user': {'id': 1, 'nickname': 'a'}};
      const path = '$models/reply_models.dart';
      await generate('model:reply', json, entity: false);
      final flat = publicApi(read(path));
      expect(flat, contains('  final ReplyUser? user;'));
      await generate('model:reply', json, confirm: (_) => true);
      expect(publicApi(read(path)), flat);
    });

    test('refuses to remove a fromEntity that other classes use', () async {
      const order = {'id': 1, 'no': 'x'};
      const refund = {'id': 1, 'order': order};
      await generate('model:order', order);
      await generate('model:refund', refund);
      await expectRejected(
          () => generate('model:order', order, entity: false, confirm: (_) => true),
          contains('Refund（refund_models.dart）使用了 Order.fromEntity'));
      // 按提示先处理 Refund；留下的 ApiRefundEntity 还在使用 ApiOrderEntity
      await generate('model:refund', refund, entity: false, confirm: (_) => true);
      expect(output.toString(), contains('以前生成的 ApiRefundEntity 这次没有用到'));
      await generate('model:order', order, entity: false, confirm: (_) => true);
      expect(output.toString(), isNot(contains('没有用到')));

      // 以前生成、这次没有用到的类也算
      await generate('model:trip', {'leg': {'stop': {'x': 1}}});
      await expectRejected(
          () => generate('model:trip', {'stop': {'x': 1}}, entity: false, confirm: (_) => true),
          contains('Leg（trip_models.dart）使用了 Stop.fromEntity'));
    });

    test('keeps imports and parts that other classes still use', () async {
      const path = '$models/order_models.dart';
      await generate('model:order', {'id': 1});
      await generate('model:bill on order', {'id': 1}, entity: false);
      await generate('model:order', {'id': 1}, entity: false, confirm: (_) => true);
      expect(read(path), isNot(contains('api_order_entity')));
      await generate('model:order', {'id': 1}, confirm: (_) => true);
      expect(
          read(path),
          startsWith("import 'package:json_annotation/json_annotation.dart';\n\n"
              "import 'api_order_entity.dart';\n\npart 'order_models.g.dart';\n\n"));
    });
  });

  group('existing files', () {
    test('append to the template files and reuse or avoid their classes', () async {
      final before = snapshot();
      final json = {
        'token': 'x',
        'user_profile': {'id': 1},
        'user': {'name': 'x'},
        'message': {'chat_message': {'id': 1}},
      };
      final changed = await generate('model:login_info on auth', json);
      expect(changed.keys, unorderedEquals([authModels, authEntity]));
      for (final path in changed.keys) {
        // 原有内容不变，import 和 part 不重复
        expect(changed[path], startsWith(before[path]!), reason: path);
      }
      expect(
          changed[authEntity],
          allOf(
            contains('  @JsonKey(name: \'user_profile\')\n  final ApiUserEntity? userProfile;\n'
                '  final ApiLoginInfoUserEntity? user;\n'),
            isNot(contains('class ApiUserProfileEntity')),
          ));
      expect(
          changed[authModels],
          allOf(
            contains('  final UserProfile? userProfile;\n  final LoginInfoUser? user;\n'),
            // ChatMessage 只能手动构造
            contains('final MessageChatMessage? chatMessage;'),
          ));
      expect(output.toString(), contains('复用已有的类 UserProfile（auth_models.dart）\x1B'));

      await generate('model:login_info on auth', json);
      expect(output.toString(), contains('没有需要修改的内容'));
    });

    for (final entity in [true, false]) {
      final mode = entity ? 'entity' : 'no entity';

      test('reuse nested classes only when they can hold the JSON ($mode)', () async {
        const variant = {
          'id': 1,
          'price': 99,
          'score': 1.5,
          'start_time': 1700000000,
          'is_hot': 1,
          'region': 'SZ',
          'memo': null,
          'tags': ['a'],
          'maker': {'name': 'x'},
          // 不全是时间戳，类型为 int
          'parts': [
            {'no': 1, 'end_time': 0},
            {'no': 2, 'end_time': 1700000000},
          ],
        };
        await generate('model:product', {'variant': variant}, entity: entity);
        for (final (i, (key, value, reused)) in <(String, Object?, bool)>[
          ('id', 'a', true),
          ('price', null, true),
          ('score', 2, true),
          ('memo', 'x', true),
          ('tags', <Object?>[], true),
          ('maker', {'name': 'y'}, true),
          ('price', 99.5, false),
          ('start_time', 1700000000000, false),
          ('start_time', 0, false),
          ('is_hot', 2, false),
          ('region', {'code': '44'}, false),
          ('tags', [1], false),
          ('tags', ['a', null], false),
          ('maker', {'name': 1}, false),
          ('parts', [{'no': 1}, {'no': 'x'}], false),
          ('leaf', true, false),
        ].indexed) {
          await generate('model:cart$i', {'variant': {...variant, key: value}}, entity: entity);
          expect(read('$models/cart${i}_models.dart'),
              contains('final ${reused ? 'Variant' : 'Cart${i}Variant'}? variant;'),
              reason: '$key: $value');
          expect(
              output.toString(),
              reused
                  ? contains('复用已有的类 Variant（product_models.dart）\x1B')
                  : contains('没有复用已有的类 Variant（product_models.dart），与 JSON 不一致的字段: $key'));
        }
      });

      test('running a command again changes nothing ($mode)', () async {
        await generate('model:a_item', {'owner': {'id': 1, 'nickname': 'a'}}, entity: entity);
        await generate('model:refund on trade', {'item': {'id': 1, 'sku': 'x'}}, entity: entity);
        for (final (command, json, types) in [
          (
            'model:b_item',
            {
              'owners': [
                {'id': 1, 'company': 'a'},
              ],
              'owner': {'id': 1, 'company': 'b'},
            },
            ['final List<BItemOwner> owners;', 'final BItemOwner? owner;']
          ),
          (
            'model:trade',
            {
              'item': {'color': 's'},
              'items': [
                {'id': 1, 'price': 2.5},
              ],
            },
            ['final TradeItem? item;', 'final List<TradeItem2> items;']
          ),
        ]) {
          final changed = await generate(command, json, entity: entity);
          expect(changed['$models/${command.split(':').last}_models.dart'],
              allOf([for (final type in types) contains(type)]));
          expect(await generate(command, json, entity: entity), isEmpty, reason: command);
        }
      });

      test('avoid the names of the packages used by the project ($mode)', () async {
        await generate('model:account', {
          for (final key in ['provider', 'level', 'ref', 'family']) key: {'name': 'x'},
        }, entity: entity);
        for (final name in ['Provider', 'Level', 'Ref', 'Family']) {
          expect(read('$models/account_models.dart'), contains('class Account$name {'));
        }
        await generate('model:level', {'name': 'x'}, entity: entity);
        expect(output.toString(), contains('Level 与 Flutter、常用依赖或 Dart SDK 中的类重名'));
      });

      test('only ids need a value ($mode)', () async {
        final changed = await generate('model:card', {
          'id': 1.5,
          'flags': [
            {'id': true},
          ],
        }, entity: entity);
        expect(
            changed['$models/card_models.dart'],
            allOf(contains('const Card({this.id = 0, this.flags = const []});'),
                contains('const Flag({this.id = false});')));
        expect(await generate('model:card', {'id': 1.5}, entity: entity, confirm: (_) => true),
            isNotEmpty);
      });
    }

    test('import reused classes of other files', () async {
      await generate('model:account', {
        'owners': [
          {'user_profile': {'id': 1}},
        ],
      });
      expect(
          read('$models/account_models.dart'),
          startsWith("import 'api_account_entity.dart';\nimport 'auth_models.dart';\n\n"));
      expect(
          read('$models/api_account_entity.dart'),
          startsWith("import 'package:json_annotation/json_annotation.dart';\n\n"
              "import 'api_auth_entity.dart';\n\npart 'api_account_entity.g.dart';\n\n"));

      // UserProfile 没有 fromJson，不能用在直接解析 JSON 的模型中
      await generate('model:visit', {'user_profile': {'id': 1}}, entity: false);
      expect(read('$models/visit_models.dart'), contains('class VisitUserProfile {'));
      // Account 可以
      await generate('model:trip', {'account': {'owners': <Object?>[]}}, entity: false);
      expect(read('$models/trip_models.dart'),
          allOf(contains("import 'account_models.dart';"), contains('final Account? account;')));

      // 不再使用时去掉 import
      await generate('model:trip', {'id': 1}, entity: false, confirm: (_) => true);
      expect(read('$models/trip_models.dart'), isNot(contains('account_models')));
      expect(output.toString(), contains('Trip 的字段变化: 去掉 account（JSON 中没有）'));
    });

    test('follow the import lint of the project', () async {
      write('analysis_options.yaml',
          'linter:\n  rules:\n    always_use_package_imports: true\n');
      await generate('model:order', {'id': 1});
      expect(read('lib/core/models/order_models.dart'),
          contains("import 'package:shop/core/models/api_order_entity.dart';"));
      expect(await generate('model:order', {'id': 1}), isEmpty);

      // 不再使用实体时去掉
      await generate('model:order', {'id': 1}, entity: false, confirm: (_) => true);
      expect(read('lib/core/models/order_models.dart'), isNot(contains('api_order_entity.dart')));
    });

    test('add the import and part to files that have neither', () async {
      final before = read('$models/message_models.dart');
      await generate('model:receipt on message', {'id': 1}, entity: false);
      expect(
          read('$models/message_models.dart'),
          startsWith("import 'package:json_annotation/json_annotation.dart';\n\n"
              "part 'message_models.g.dart';\n\n$before\n@JsonSerializable(createToJson: false)\n"
              'class Receipt {'));
    });

    test('reject a model whose classes are declared elsewhere', () async {
      for (final (command, message) in [
        ('model:user_profile on user', '类 UserProfile 已在 $authModels 中声明'),
        ('model:user', '类 ApiUserEntity 已在 $authEntity 中声明'),
        ('model:chat_message on auth', '类 ChatMessage 已在 $models/message_models.dart 中声明'),
      ]) {
        await expectRejected(() => generate(command, {'id': 1}), contains(message));
      }
      write('$models/protocol/signal.dart', 'enum Signal { a }\n');
      await expectRejected(() => generate('model:signal', {'id': 1}), contains('protocol/signal.dart'));
      // 不生成实体时只看业务模型
      expect(await generate('model:user', {'id': 1}, entity: false),
          contains('$models/user_models.dart'));
    });

    test('never replace handwritten classes', () async {
      for (final (name, member) in [
        ('user_profile', 'UserProfile.fromEntity'),
        ('session', 'Session'),
        ('login', 'ApiLoginEntity'),
      ]) {
        await expectRejected(
            () => generate('model:$name on auth', {'id': 1}, confirm: (_) => true),
            allOf(contains('手写的内容'), contains(member)));
      }
    });
  });

  group('regenerating', () {
    const path = '$models/order_models.dart';
    const entityPath = '$models/api_order_entity.dart';

    test('replaces only the classes of this model', () async {
      await generate('model:order', {'id': 1, 'address': {'city': 'x'}});
      // 只追加，不需要确认
      await generate('model:order_item on order', {'sku': {'name': 'x'}});
      final item = read(path).split('\n\nclass OrderItem ').last;
      final sku = read(entityPath).split('class ApiOrderItemEntity ').last;
      write(path, "${read(path)}\n// mine\nextension OrderX on Order {}\n");
      write(entityPath, "import 'dart:convert';\n\n${read(entityPath)}\nconst codec = json;\n");

      final confirmations = <String>[];
      final changed = await generate('model:order', {
        'id': 1,
        'address': {'city': 'x', 'zip': 1},
        'coupon': {'code': 'x'},
      }, confirm: (message) {
        confirmations.add(message);
        return true;
      });
      expect(confirmations, hasLength(1));
      expect(changed.keys, unorderedEquals([path, entityPath]));
      expect(
          read(path),
          stringContainsInOrder([
            'class Order {\n  const Order({required this.id, this.address, this.coupon});',
            "class Address {\n  const Address({this.city = '', this.zip = 0});",
            'class OrderItem $item',
            '\n// mine\nextension OrderX on Order {}\n\n/// Order 的嵌套模型\nclass Coupon {',
          ]));
      expect(
          read(entityPath),
          allOf(startsWith("import 'dart:convert';\n\nimport 'package:json_annotation"),
              contains('class ApiOrderItemEntity $sku'), contains('const codec = json;')));
    });

    test('asks before changing a class and writes nothing when refused', () async {
      await generate('model:order', {'id': 1});
      final before = snapshot();
      final changed = await generate('model:order', {'id': 1, 'a': 1},
          confirm: (_) => false, runBuildRunner: () => fail('nothing was written'));
      expect(changed, isEmpty);
      expect(snapshot(), before);
    });

    test('keeps added methods, comments and formatting', () async {
      const json = {'id': 1, 'gone': 1, 'price': 1, 'count': 1};
      await generate('model:order', json);
      replace(path, '/// 业务模型：非空字段、有默认值\n', '/// 订单\n');
      replace(path, '  final int price;\n', '  // 单位：分\n  final int price; // 不含运费\n');
      replace(path, '  final int count;\n}', '''
  final int count;

  /// 合计
  int get total {
    final map = {'a': price * count};
    return map['a']!;
  }

  @override
  bool operator ==(Object other) => other is Order && other.id == id;
  @override
  int get hashCode => id.hashCode;

  static const max = {1: 'x'};
}''');
      expect(await generate('model:order', json), isEmpty);

      final edited = read(path);
      await generate('model:order', {'id': 1, 'price': 1.5, 'count': 1, 'title': ''},
          confirm: (_) => true);
      expect(output.toString(), contains('Order 的字段变化: 去掉 gone（JSON 中没有），price 由 int 改为 double'));
      expect(read(path), contains('/// 订单\nclass Order {'));
      expect(
          read(path),
          endsWith(edited
              .substring(edited.indexOf('  final String id;'))
              .replaceFirst('  final int gone;\n', '')
              .replaceFirst('int price;', 'double price;')
              .replaceFirst('int count;\n', 'int count;\n  final String title;\n')));
    });

    test('ignores formatting done by dart format', () async {
      await generate('model:order', order);
      final formatted = read(path)
          .replaceAll('=> Order(\n', '=>\n      Order(\n')
          .replaceAll('        ', '    ')
          .replaceFirst("const Address({this.city = ''})", "const Address({\n    this.city = '',\n  })");
      write(path, formatted);
      expect(await generate('model:order', order), isEmpty);
    });

    test('refuses to drop handwritten changes', () async {
      final json = {'id': 1, 'price': 1, 'item': {'name': 'x'}};
      await generate('model:order', json);
      final original = snapshot();
      for (final (file, from, to, message) in [
        // 多出的字段
        (path, '  final int price;\n', '  final int price;\n  final bool selected;\n',
            '类 Order 有手写的内容（Order）'),
        (path, 'price: entity?.price ?? 0', 'price: (entity?.price ?? 0) ~/ 100',
            '类 Order 有手写的内容（Order.fromEntity）'),
        (path, 'class Order {', 'class Order extends Object {', '类 Order 有手写的内容（class Order）'),
        (entityPath, '  final int? price;', "  @JsonKey(name: 'cost')\n  final int? price;",
            '类 ApiOrderEntity 有手写的内容'),
        (path, "this.name = ''", "this.name = '-'", '删除类上方的注释“/// Order 的嵌套模型”'),
      ]) {
        original.forEach(write);
        replace(file, from, to);
        await expectRejected(() => generate('model:order', {...json, 'b': 1}, confirm: (_) => true),
            contains(message));
      }

      // 新字段与手动添加的方法重名
      original.forEach(write);
      replace(path, '  final int price;\n', '  final int price;\n\n  bool get isNew => true;\n');
      await expectRejected(
          () => generate('model:order', {...json, 'is_new': 1}, confirm: (_) => true),
          contains('类 Order 有手写的内容（isNew）'));

      // 按提示删除注释后直接复用
      original.forEach(write);
      replace(path, "this.name = ''", "this.name = '-'");
      replace(path, '/// Order 的嵌套模型\n', '');
      await generate('model:order', {...json, 'b': 1}, confirm: (_) => true);
      expect(output.toString(), contains('复用已有的类 Item'));
      expect(read(path), contains("this.name = '-'"));
    });

    test('refuses to drop handwritten fields', () async {
      const json = {'id': 1, 'price': 1};
      const field = '  final int price;\n';
      await generate('model:order', json, entity: false);
      replace(path, 'this.price = 0', 'this.price = 0, this.selected = false');
      replace(path, field, '$field  /// 本地状态\n  final bool selected;\n');
      await expectRejected(() => generate('model:order', json, entity: false, confirm: (_) => true),
          contains('类 Order 的字段 selected 是手动添加的或有注释'));
      // 没有注释时与旧 JSON 生成的字段无法区分，覆盖前提示
      replace(path, '  /// 本地状态\n', '');
      final confirmations = <String>[];
      await generate('model:order', json, entity: false, confirm: (message) {
        confirmations.add(output.toString());
        return true;
      });
      expect(confirmations.single, contains('Order 的字段变化: 去掉 selected（JSON 中没有）'));

      await generate('model:bill', json);
      const billEntity = '$models/api_bill_entity.dart';
      replace(billEntity, 'this.price', 'this.price, this.coupon');
      const price = '  final int? price;\n';
      replace(billEntity, price, '$price  final String? coupon;\n');
      await expectRejected(() => generate('model:bill', json, confirm: (_) => true),
          contains('类 ApiBillEntity 的字段 coupon 是手动添加的或有注释'));
    });

    test('keeps or reports comments inside changed members', () async {
      const json = {'id': 1, 'order_no': 'x', 'price': 1, 'is_paid': 1, 'memo': '', 'title': ''};
      await generate('model:order', json);
      replace(path, 'class Order {', 'class Order /* 订单 */ {');
      replace(path, 'this.price = 0,', 'this.price = 0, // 单位：分');
      replace(path, '        price: entity', '        // 由服务端计算\n        price: entity');
      replace(path, 'isPaid: entity', 'isPaid: /* 0/1 */ entity');
      replace(entityPath, "@JsonKey(name: 'order_no')", "@JsonKey(name: 'order_no') // 订单号");
      expect(await generate('model:order', json), isEmpty);

      await generate('model:order', {...json, 'n': 1}, confirm: (_) => true);
      expect(output.toString(),
          contains('Order 中的这些注释会丢失，需要时请移到字段上方: // 单位：分 // 由服务端计算 /* 0/1 */'));
      expect(read(path), contains('class Order /* 订单 */ {'));
      expect(read(entityPath),
          contains("  @JsonKey(name: 'order_no') // 订单号\n  final String? orderNo;\n"));
      // 字段的类型变化时移到上方
      await generate('model:order', {...json, 'order_no': 1, 'n': 1}, confirm: (_) => true);
      expect(read(entityPath),
          contains("  // 订单号\n  @JsonKey(name: 'order_no')\n  final int? orderNo;\n"));
    });

    test('nested classes used by other models are kept', () async {
      await generate('model:order', {'item': {'sku': 'a'}, 'address': {'city': 'x'}});
      await generate('model:refund on order', {'item': {'sku': 'a'}});
      expect(read(path), contains('final Item? item;'));
      final json = {'item': {'sku': 'a', 'count': 1}, 'address': {'zip': 1}};
      await generate('model:order', json, confirm: (_) => true);
      expect(
          output.toString(),
          allOf(contains('没有复用已有的类 Item（order_models.dart），与 JSON 不一致的字段: count'),
              contains('Order 的字段变化: item 由 Item? 改为 OrderItem?')));
      expect(
          read(path),
          allOf(contains("const Item({this.sku = ''});"), contains('final OrderItem? item;'),
              contains('final int zip;')));

      // Refund 换成自己的类后，Item 不再有人使用；Order 的字段类型仍不变
      await generate('model:refund on order', {'item': {'sku': 'a', 'size': 1}},
          confirm: (_) => true);
      expect(await generate('model:order', json), isEmpty);

      // 单独生成过的类不再随 Order 重新生成
      await generate('model:address on order', {'zip': 1, 'street': 'x'}, confirm: (_) => true);
      expect(read(path), contains('\n}\n\nclass Address {\n'));
      expect(await generate('model:order', json), isEmpty);
      expect(output.toString(), contains('复用已有的类 Address（order_models.dart）'));
    });

    test('a nested class generated on its own takes over the classes only it uses', () async {
      const item = {
        'sku': 'x',
        'maker': {'r': 1},
        'spec': {'w': 1},
      };
      await generate('model:order', {'spec': {'w': 1}, 'item': item});
      await generate('model:item on order', {...item, 'stock': 1}, confirm: (_) => true);
      expect(
          read(path),
          allOf(contains('/// Item 的嵌套模型\nclass Maker'), contains('/// Order 的嵌套模型\nclass Spec'),
              isNot(contains('/// Order 的嵌套模型\nclass Maker'))));
      expect(read(entityPath),
          contains('/// ApiItemEntity 的嵌套模型\n@JsonSerializable()\nclass ApiMaker'));
      final next = {
        ...item,
        'stock': 1,
        'maker': {'r': 1, 'g': 2},
      };
      await generate('model:item on order', next, confirm: (_) => true);
      expect(read(path), contains('const Maker({this.r = 0, this.g = 0});'));
      expect(await generate('model:order', {'spec': {'w': 1}, 'item': next}), isEmpty);
    });

    test('nested classes are not mixed up with shared ones of another structure', () async {
      final json = {
        'address': {'id': 1, 'city': 'x'},
        'shop': {'address': {'id': 1, 'lat': 1}},
      };
      await generate('model:order', json);
      expect(read(path), contains('final ShopAddress? address;'));
      // Address 被 Refund 使用后，Shop 的地址仍是 ShopAddress
      await generate('model:refund on order', {'address': {'id': 1}});
      expect(await generate('model:order', json), isEmpty);
      // 同一个 JSON 中的另一种结构、完全不同的结构都不复用
      await generate('model:visit', {'address': json['address'], 'market': json['shop']});
      expect(read('$models/visit_models.dart'),
          allOf(contains('final Address? address;'), contains('final MarketAddress? address;')));
      await generate('model:trip', {'address': {'street': 'x'}});
      expect(read('$models/trip_models.dart'), contains('final TripAddress? address;'));
    });

    test('mentions nested classes that are no longer used', () async {
      await generate('model:order', {'id': 1, 'address': {'city': 'x'}});
      await generate('model:order', {'id': 1}, confirm: (_) => true);
      expect(output.toString(), contains('以前生成的 ApiAddressEntity、Address 这次没有用到'));
      expect(read(path), contains('class Address {'));
    });

    test('keeps CRLF line endings', () async {
      await generate('model:order', {'id': 1});
      write(path, read(path).replaceAll('\n', '\r\n'));
      await generate('model:order', {'id': 1, 'a': 1}, confirm: (_) => true);
      expect(read(path), contains('  final int a;\r\n'));
      expect(read(path).replaceAll('\r\n', ''), isNot(contains('\n')));
    });
  });

  test('unwraps envelopes and pages', () async {
    const item = {'title': 'x'};
    for (final (i, (json, notes)) in [
      ({'code': 0, 'message': '', 'data': item}, ['统一响应']),
      ({'code': 0, 'msg': '', 'data': {'list': [item], 'total': 1}}, ['统一响应', '分页结构']),
      ([item, item], <String>[]),
    ].indexed) {
      final changed = await generate('model:item$i on a$i', json);
      expect(changed['$models/a${i}_models.dart'], contains('final String title;'));
      expect(output.toString(), allOf([for (final note in notes) contains(note)]));
      expect(output.toString(), isNot(contains('PageData')));
    }
    await generate('model:cart', {'list': [item], 'total': 2, 'coupon_id': 3});
    expect(output.toString(), contains('未按分页结构拆开'));
    await expectRejected(() => generate('model:b', {'code': 0, 'msg': '', 'data': null}),
        contains('不是 JSON 对象'));
  });

  group('requests', () {
    test('are named after their sorted fields and keep the sample types', () async {
      final changed = await generate('request', {
        'user_id': 5,
        'is_new': 1,
        'birth_time': 1700000000,
        'note': null,
        'from': {'lat': 1, 'lng': 2.5},
        'to': {'lat': 1.5, 'lng': 2},
        'lines': [
          {'sku_id': 'a', 'count': 1, 'gift': 'x'},
          {'sku_id': 'b', 'count': 1, 'gift': null},
        ],
      });
      expect(changed.keys, [requests]);
      expect(changed[requests], endsWith(r'''

@JsonSerializable(createFactory: false)
class ApiRequestBirthTimeFromIsNewLinesNoteToUserIdModel {
  const ApiRequestBirthTimeFromIsNewLinesNoteToUserIdModel({
    required this.userId,
    required this.isNew,
    required this.birthTime,
    required this.note,
    required this.from,
    required this.to,
    required this.lines,
  });

  @JsonKey(name: 'user_id')
  final int userId;
  @JsonKey(name: 'is_new')
  final int isNew;
  @JsonKey(name: 'birth_time')
  final int birthTime;
  final Object? note;
  final ApiRequestLatLngModel from;
  final ApiRequestLatLngModel to;
  final List<ApiRequestCountGiftSkuIdModel> lines;

  Map<String, dynamic> toJson() =>
      _$ApiRequestBirthTimeFromIsNewLinesNoteToUserIdModelToJson(this);
}

@JsonSerializable(createFactory: false)
class ApiRequestLatLngModel {
  const ApiRequestLatLngModel({required this.lat, required this.lng});

  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => _$ApiRequestLatLngModelToJson(this);
}

@JsonSerializable(createFactory: false)
class ApiRequestCountGiftSkuIdModel {
  const ApiRequestCountGiftSkuIdModel({
    required this.skuId,
    required this.count,
    this.gift,
  });

  @JsonKey(name: 'sku_id')
  final String skuId;
  final int count;
  final String? gift;

  Map<String, dynamic> toJson() => _$ApiRequestCountGiftSkuIdModelToJson(this);
}
'''));
      expect(output.toString(),
          contains('嵌套的入参模型: ApiRequestLatLngModel、ApiRequestCountGiftSkuIdModel'));
    });

    test('share the class of an existing field set', () async {
      expect(
          await generate('request', {'page_size': 20, 'page': 1},
              runBuildRunner: () => fail('nothing changed')),
          isEmpty);
      expect(output.toString(), contains('入参模型: ApiRequestPagePageSizeModel（$requests）'));
      await expectRejected(() => generate('request', {'pageSize': 20, 'page': 1}),
          contains('pageSize 的键名是 page_size'));
      await expectRejected(
          () => generate('request', {'page_size': '20', 'page': 1}), contains('类型是 int'));
      await expectRejected(
          () => generate('request', {'a': {'x_y': 1}, 'b': {'xY': 1}}), contains('统一键名'));
    });

    test('support objects nested in objects with the same fields', () async {
      await generate('request', {
        'name': 'a',
        'child': {'name': 'b', 'child': {'name': 1, 'child': null}},
      });
      expect(
          read(requests),
          contains('  const ApiRequestChildNameModel({required this.name, this.child});\n\n'
              '  final Object? name;\n  final ApiRequestChildNameModel? child;\n'));
    });

    test('are used for model names ending with _request', () async {
      final changed = await generate(
          'model:sms_login_request on auth', {'phone': '1', 'code': '2', 'data': 1, 'msg': ''});
      expect(changed.keys, [requests]);
      expect(
          output.toString(),
          contains('sms_login_request 是入参模型，按字段组合命名: '
              'ApiRequestCodeDataMsgPhoneModel（$requests）'));
    });

    test('reject a name or module', () async {
      for (final command in ['request:login', 'request on auth', 'request extra']) {
        await expectLater(generate(command, {'a': 1}), throwsFormatException, reason: command);
      }
    });

    test('skip build_runner when toJson is written by hand', () async {
      write(requests, "/// 手写\nclass ApiRequestIdModel {}\n");
      await generate('request', {'name': 'x'}, runBuildRunner: () => fail('no part file'));
      expect(read(requests), contains("'name': name,"));
    });
  });

  test('fetches from a url and runs build_runner after writing', () async {
    var built = false;
    await generate(
      'model on user_center from https://example.com/api/userDetail?token=abc',
      {'code': 0, 'msg': '', 'data': {'title': 'x'}},
      runBuildRunner: () async {
        built = file('$models/user_center_models.dart').existsSync();
        return false;
      },
      result: false,
    );
    expect(built, isTrue);
    expect(read('$models/api_user_center_entity.dart'), contains('class ApiUserDetailEntity {'));
    expect(output.toString(), isNot(contains('delete-conflicting-outputs')));
  });

  test('works without the template files', () async {
    file(models).parent.deleteSync(recursive: true);
    expect(
        (await generate('model:cart', {'id': 1}))['$models/index.dart'],
        "library;\n\nexport 'api_cart_entity.dart';\nexport 'cart_models.dart';\n");
    await generate('request', {'id': 1});
    expect(read('$models/index.dart'), contains("export 'api_request_models.dart';"));
  });

  test('rejects bad arguments', () async {
    for (final command in [
      'model:A',
      'model:map',
      'model:a extra',
      'model:api_user_entity on user',
      'model:page on api_request',
      'model:a from ftp://example.com/a.json',
      'model from https://example.com/users/12',
    ]) {
      await expectLater(generate(command, {'a': 1}), throwsFormatException, reason: command);
    }
  });
}
