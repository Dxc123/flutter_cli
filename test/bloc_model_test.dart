import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli/cli_codegen/flutter_project.dart';
import 'package:cli/cli_codegen/command_args.dart';
import 'package:cli/cli_bloc/generate_model.dart';
import 'package:cli/cli_codegen/json_model.dart';
import 'package:cli/cli_codegen/json_source.dart';
import 'package:cli/cli_create_project/project_type.dart';
import 'package:cli/cli_create_project/templates.g.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// `generate model`：JSON → json_serializable 模型。
void main() {
  GeneratedModels run(Object? json,
          {String name = 'order', Map<String, ExistingClass> existing = const {}}) =>
      generateModels(jsonDecode(jsonEncode(json)), name: name, existing: existing);

  /// 文件名 → 源码
  Map<String, String> generate(Object? json,
          {String name = 'order', Map<String, ExistingClass> existing = const {}}) =>
      {for (final f in run(json, name: name, existing: existing).files) f.fileName: f.source};

  /// 根模型的源码
  String root(Object? json, {String name = 'order'}) => generate(json, name: name)['$name.dart']!;

  test('generates the template layout for a realistic response', () {
    final result = run({
      'code': 0,
      'msg': 'success',
      'data': {
        'id': 1001,
        'order_no': 'A1',
        'user_id': '7',
        'amount': 12.5,
        'count': 2,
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
        'extra': <String, Object?>{},
      },
    });
    expect({for (final f in result.files) f.fileName: f.className},
        {'order.dart': 'Order', 'address.dart': 'Address', 'goods_item.dart': 'GoodsItem'});
    expect(result.converters, {
      'StringConverter',
      'IntBoolConverter',
      'TimestampConverter',
      'MillisTimestampConverter',
    });
    expect(result.files[0].source, r'''
import 'package:json_annotation/json_annotation.dart';

import '../converters/int_bool_converter.dart';
import '../converters/millis_timestamp_converter.dart';
import '../converters/string_converter.dart';
import '../converters/timestamp_converter.dart';
import 'address.dart';
import 'goods_item.dart';

part 'order.g.dart';

@JsonSerializable()
class Order {
  const Order({
    required this.id,
    this.orderNo = '',
    this.userId = '',
    this.amount = 0,
    this.count = 0,
    this.isPaid = false,
    this.isGift = false,
    this.createdAt,
    this.paidTime,
    this.remark,
    this.tags = const [],
    this.address,
    this.goodsItems = const [],
    this.extra,
  });

  @StringConverter()
  final String id;

  @JsonKey(name: 'order_no', defaultValue: '')
  final String orderNo;

  @JsonKey(name: 'user_id')
  @StringConverter()
  final String userId;

  @JsonKey(defaultValue: 0)
  final double amount;

  @JsonKey(defaultValue: 0)
  final int count;

  @JsonKey(name: 'is_paid')
  @IntBoolConverter()
  final bool isPaid;

  @JsonKey(defaultValue: false)
  final bool isGift;

  @JsonKey(name: 'created_at')
  @TimestampConverter()
  final DateTime? createdAt;

  @JsonKey(name: 'paid_time')
  @MillisTimestampConverter()
  final DateTime? paidTime;

  final Object? remark;

  @JsonKey(defaultValue: [])
  final List<String> tags;

  final Address? address;

  @JsonKey(name: 'goods_items', defaultValue: [])
  final List<GoodsItem> goodsItems;

  final Map<String, dynamic>? extra;

  factory Order.fromJson(Map<String, dynamic> json) => _$OrderFromJson(json);

  Map<String, dynamic> toJson() => _$OrderToJson(this);
}
''');
    expect(result.files[1].source, r'''
import 'package:json_annotation/json_annotation.dart';

part 'address.g.dart';

/// Order 的嵌套模型
@JsonSerializable()
class Address {
  const Address({this.city = ''});

  @JsonKey(defaultValue: '')
  final String city;

  factory Address.fromJson(Map<String, dynamic> json) =>
      _$AddressFromJson(json);

  Map<String, dynamic> toJson() => _$AddressToJson(this);
}
''');
    expect(
        result.files[2].source,
        allOf(
            contains("const GoodsItem({required this.id, this.price = 0, this.name = ''});"),
            contains('final double price;')));
  });

  test('request models only have toJson and required non-null fields', () {
    final files = generate({
      'phone': '1',
      'user_id': 5,
      'is_new': 1,
      'birth_time': 1700000000,
      'note': null,
      'address': {'city': 'x'},
      'items': [
        {'sku_id': 'a', 'count': 1},
      ],
    }, name: 'create_order_request');
    // 嵌套类带前缀，不占用响应模型的 Address、Item
    expect(files.keys, [
      'create_order_request.dart',
      'create_order_request_address.dart',
      'create_order_request_item.dart',
    ]);
    // 时间字段可空：DateTime? 的转换器对不可空字段不生效
    expect(files['create_order_request.dart'], r'''
import 'package:json_annotation/json_annotation.dart';

import '../converters/int_bool_converter.dart';
import '../converters/timestamp_converter.dart';
import 'create_order_request_address.dart';
import 'create_order_request_item.dart';

part 'create_order_request.g.dart';

@JsonSerializable(createFactory: false)
class CreateOrderRequest {
  const CreateOrderRequest({
    required this.phone,
    required this.userId,
    required this.isNew,
    required this.birthTime,
    required this.note,
    required this.address,
    required this.items,
  });

  final String phone;

  @JsonKey(name: 'user_id')
  final int userId;

  @JsonKey(name: 'is_new')
  @IntBoolConverter()
  final bool isNew;

  @JsonKey(name: 'birth_time')
  @TimestampConverter()
  final DateTime? birthTime;

  final Object? note;

  final CreateOrderRequestAddress address;

  final List<CreateOrderRequestItem> items;

  Map<String, dynamic> toJson() => _$CreateOrderRequestToJson(this);
}
''');
    expect(files['create_order_request_item.dart'], r'''
import 'package:json_annotation/json_annotation.dart';

part 'create_order_request_item.g.dart';

/// CreateOrderRequest 的嵌套模型
@JsonSerializable(createFactory: false)
class CreateOrderRequestItem {
  const CreateOrderRequestItem({required this.skuId, required this.count});

  @JsonKey(name: 'sku_id')
  final String skuId;

  final int count;

  Map<String, dynamic> toJson() => _$CreateOrderRequestItemToJson(this);
}
''');
  });

  test('request fields missing or null in some samples are optional', () {
    final files = generate({
      'lines': [
        {'sku': 'a', 'note': 'gift', 'coupon': {'code': 'c'}, 'is_new': 1},
        {'sku': 'b', 'note': null},
      ],
    }, name: 'create_bill_request');
    expect(
        files['create_bill_request_line.dart'],
        allOf(
          contains('    required this.sku,\n    this.note,\n    this.coupon,\n    this.isNew,\n'),
          contains('final String sku;'),
          contains('final String? note;'),
          contains('final CreateBillRequestLineCoupon? coupon;'),
          contains('  @IntBoolConverter()\n  final bool? isNew;'),
        ));
  });

  group('field names', () {
    test('are valid, unique, and mapped to the raw key only when they differ', () {
      final source = root({
        'nickName': '',
        'class': '',
        '2fa_on': '',
        '姓名': '',
        '年龄': '',
        'user_name': '',
        'userName': '',
        'hashCode': '',
        'to_json': '',
        'int': '',
        'HTTPCode': '',
      });
      final names = [
        for (final m in RegExp(r"@JsonKey\((?:name: '(.*?)', )?defaultValue: ''\)\n"
                r'  final String (\w+);')
            .allMatches(source))
          '${m[1]} ${m[2]}'
      ];
      expect(names, [
        'null nickName',
        'class classValue',
        '2fa_on value2faOn',
        '姓名 field',
        '年龄 field2',
        'user_name userName',
        'userName userName2',
        'hashCode hashCodeValue',
        'to_json toJsonValue',
        'int intValue',
        'HTTPCode httpCode',
      ]);
    });

    test('escape quotes, dollars, backslashes and line breaks', () {
      expect(root({'a\'b\$c\\d\ne': 1}), contains(r"@JsonKey(name: 'a\'b\$c\\d\ne', defaultValue: 0)"));
    });
  });

  group('converters', () {
    test('ids become String only for int or String values', () {
      final source = root({'_id': 1, 'shopId': 'x', 'parent_id': null, 'paid': 5, 'card_id': 1.5});
      expect(
          source,
          stringContainsInOrder([
            'required this.id,',
            "this.shopId = '',",
            'this.parentId,',
            "@JsonKey(name: '_id')\n  @StringConverter()\n  final String id;",
            '\n\n  @StringConverter()\n  final String shopId;',
            "@JsonKey(name: 'parent_id')\n  final Object? parentId;",
            'final int paid;',
            'final double cardId;',
          ]));
    });

    test('an id of unknown type is optional', () {
      expect(root({'id': null}), contains('const Order({this.id});\n\n  final Object? id;'));
    });

    test('0/1 flags become bool only with an is/has/can prefix', () {
      final source =
          root({'has_vip': 0, 'canEdit': 1, 'is_level': 3, 'island': 1, 'is_on': true});
      expect(
          source,
          stringContainsInOrder([
            "@JsonKey(name: 'has_vip')\n  @IntBoolConverter()\n  final bool hasVip;",
            '\n\n  @IntBoolConverter()\n  final bool canEdit;',
            'final int isLevel;',
            'final int island;',
            "@JsonKey(name: 'is_on', defaultValue: false)\n  final bool isOn;",
          ]));
    });

    test('timestamps are recognised by key suffix and digits', () {
      final result = run({
        'updatedAt': 1700000000,
        'endTime': 1700000000000,
        'timestamp': 1700000000,
        'work_time': 30,
        'format': 1700000000,
        'login_at': '2026-01-01',
      });
      expect(
          result.files.single.source,
          stringContainsInOrder([
            '@TimestampConverter()\n  final DateTime? updatedAt;',
            '@MillisTimestampConverter()\n  final DateTime? endTime;',
            '@TimestampConverter()\n  final DateTime? timestamp;',
            'final int workTime;',
            'final int format;',
            'final String loginAt;',
          ]));
    });
  });

  group('lists', () {
    test('merge the keys and types of all elements', () {
      final source = generate({
        'items': [
          {'price': 1, 'name': null, 'code': 1, 'user_id': 1, 'gone': null},
          {'price': 1.5, 'name': 'x', 'code': 'a', 'user_id': 'b', 'extra': true},
        ],
      })['item.dart'];
      expect(
          source,
          stringContainsInOrder([
            'final double price;',
            'final String name;',
            'final Object? code;',
            '@StringConverter()\n  final String userId;',
            'final Object? gone;',
            'final bool extra;',
          ]));
    });

    test('support scalars, empty, mixed and nested lists', () {
      final files = generate({
        'ints': [1, 2],
        'doubles': [1, 2.5],
        'empty': <Object?>[],
        'mixed': [1, 'a'],
        'nullable': ['a', null],
        'matrix': [
          [1],
          <Object?>[],
          [2.5],
        ],
        'groups': [
          [
            {'name': 'a'},
          ],
        ],
        'blanks': [<String, Object?>{}],
      });
      expect(
          RegExp(r'final (.*) \w+;').allMatches(files['order.dart']!).map((m) => m[1]).toList(), [
        'List<int>',
        'List<double>',
        'List<Object?>',
        'List<Object?>',
        'List<Object?>',
        'List<List<double>>',
        'List<List<Group>>',
        'List<Map<String, dynamic>>',
      ]);
      expect(files.keys, ['order.dart', 'group.dart']);
    });

    test('use the singular of the key as the element class', () {
      String elementFile(String key) => generate({
            key: [
              {'a': 1},
            ],
          }).keys.last;
      expect(
        [
          'friends', 'categories', 'addresses', 'boxes', 'courses', 'statuses', 'children', //
          'movies', 'menus', 'goods', 'status', 'data', 'orderItems', 'user_list', 'ties',
        ].map(elementFile),
        [
          'friend.dart', 'category.dart', 'address.dart', 'order_box.dart', 'course.dart', //
          'status.dart', 'child.dart', 'movie.dart', 'menu.dart', 'goods.dart', 'status.dart',
          'data.dart', 'order_item.dart', 'user.dart', 'tie.dart',
        ],
      );
    });
  });

  group('nested class names', () {
    test('same shape is shared, a different shape gets the parent name', () {
      final files = generate({
        'address': {'city': 'x'},
        'buyer': {
          'address': {'city': 'y'},
        },
        'shop': {
          'address': {'lat': 1.5},
        },
      });
      expect(files.keys,
          ['order.dart', 'address.dart', 'buyer.dart', 'shop.dart', 'shop_address.dart']);
      expect(files['buyer.dart'], contains('final Address? address;'));
      expect(files['shop.dart'],
          allOf(contains("import 'shop_address.dart';"), contains('final ShopAddress? address;')));
    });

    test('avoid the root class, built-in types and invalid identifiers', () {
      expect(
          generate({
            'order': {'a': 1},
            'list': [
              {'a': 1},
            ],
            'type': {'b': 1},
            'image': {'url': ''},
            '1': {'c': 1},
            '商品': {'d': 1},
            '店铺': {'e': 1},
          }).keys,
          [
            'order.dart',
            'order_order.dart',
            'order_list.dart',
            'order_type.dart',
            'order_image.dart',
            'order_1.dart',
            'order_item.dart',
            'order_item2.dart',
          ]);
      expect(() => run({'a': 1}, name: 'map'), throwsFormatException);
    });

    test('avoid Flutter and SDK types, and warn when the model itself uses such a name', () {
      expect(
          generate({
            'file': {'a': 1},
            'locale': {'b': 1},
            'category': {'c': 1},
          }).keys,
          ['order.dart', 'order_file.dart', 'order_locale.dart', 'category.dart']);
      expect(run({'a': 1}, name: 'locale').notes.single, contains('Locale 与 Flutter'));
    });

    test('avoid classes of common packages and files of other models', () {
      final result = generateModels({
        'options': {'a': 1},
        'headers': {'b': 1},
        'gadget': {'c': 1},
      }, name: 'product', files: {'gadget.dart'});
      expect([for (final f in result.files) f.fileName],
          ['product.dart', 'product_options.dart', 'product_headers.dart', 'product_gadget.dart']);
    });

    test('reuse existing classes, but not incompatible ones', () {
      const existing = {
        'User': (uri: '../user/user.dart', reusable: true, owned: false),
        'Shop': (uri: '../shop/shop.dart', reusable: false, owned: false),
        'Coupon': (uri: 'coupon.dart', reusable: true, owned: true),
        'Item': (uri: 'item.dart', reusable: true, owned: false),
        'StringConverter': (uri: '../converters.dart', reusable: false, owned: false),
      };
      final result = run({
        'id': 1,
        'user': {'name': 'x'},
        'users': [
          {'name': 'x'},
        ],
        'shop': {'name': 'x'},
        'coupon': {'name': 'x'},
        'item': {'name': 'x'},
      }, existing: existing);
      expect([for (final f in result.files) f.fileName],
          ['order.dart', 'order_shop.dart', 'coupon.dart']);
      expect(
          result.files.first.source,
          allOf(
            contains("import '../converters.dart';\nimport '../user/user.dart';\n"
                "import 'coupon.dart';\nimport 'item.dart';\nimport 'order_shop.dart';\n"),
            contains('final User? user;'),
            contains('final List<User> users;'),
          ));
      expect(result.notes, [
        '复用已有的类 User（../user/user.dart），请确认字段一致',
        '复用已有的类 Item（item.dart），请确认字段一致',
      ]);

      // 请求模型不复用响应模型的类，但会复用自己已有的嵌套类
      final request = run({
        'user': {'name': 'x'},
        'device': {'name': 'x'},
      }, name: 'login_request', existing: {
        ...existing,
        'LoginRequestDevice': (uri: 'login_request_device.dart', reusable: true, owned: false),
      });
      expect([for (final f in request.files) f.fileName],
          ['login_request.dart', 'login_request_user.dart']);
      expect(request.files.first.source, contains('final LoginRequestDevice device;'));

      expect(() => run({'a': 1}, name: 'user', existing: existing),
          throwsA(isA<CliException>()));
    });
  });

  group('envelopes', () {
    final item = {'title': 'x'};

    test('unwrap BaseResponse, PageData and lists', () {
      final expected = root(item);
      for (final (json, notes) in [
        ({'code': 0, 'message': '', 'data': item}, 1),
        ({'list': [item], 'total': 1, 'page': 1}, 1),
        ({'code': 0, 'msg': '', 'data': {'list': [item], 'total': 1}}, 2),
        ({'code': 0, 'msg': '', 'data': [item]}, 1),
        ([item, item], 0),
      ]) {
        final result = run(json);
        expect(result.files.single.source, expected, reason: '$json');
        expect(result.notes, hasLength(notes), reason: '$json');
      }
    });

    test('keep business objects that only look like PageData', () {
      for (final json in [
        {'list': [item], 'total': 199.5},
        {'list': [item], 'total': 2, 'coupon_id': 3},
      ]) {
        final result = run(json, name: 'cart');
        expect(result.files.first.source, contains('final List<'), reason: '$json');
        expect(result.notes.single, contains('未按 PageData 拆开'));
      }
      for (final fields in [
        {'page': 1, 'has_more': false},
        // MyBatis PageHelper、Laravel
        {'pageNum': 1, 'pageSize': 10, 'startRow': 1, 'endRow': 1, 'prePage': 0, 'nextPage': 0,
          'isFirstPage': true, 'hasNextPage': false, 'navigatePages': 8, 'navigatepageNums': [1],
          'navigateFirstPage': 1, 'navigateLastPage': 1},
        {'current_page': 1, 'per_page': 15, 'last_page': 1, 'from': 1, 'to': 2},
      ]) {
        final result = run({'list': [item], 'total': 2, ...fields}, name: 'cart');
        expect(result.files.first.source, contains('final String title;'), reason: '$fields');
        expect(result.notes.single, contains('外层是 PageData'));
      }
    });

    test('leave similar objects and request bodies alone', () {
      expect(root({'code': 'a', 'data': 1}), contains('final String code;'));
      expect(root({'list': <Object?>[]}), contains('final List<Object?> list;'));
      expect(root({'list': [item], 'total': 1}, name: 'create_order_request'),
          contains('final int total;'));
    });

    test('reject anything that is not an object with fields', () {
      for (final json in [
        1,
        'secret',
        null,
        <Object?>[],
        [item, null],
        <String, Object?>{},
        {'code': 0, 'msg': '', 'data': null},
        {'list': <Object?>[], 'total': 0},
      ]) {
        expect(() => run(json), throwsA(isA<CliException>()), reason: '$json');
      }
    });
  });

  test('wraps signatures longer than 80 columns', () {
    const name = 'very_long_business_statistics_overview';
    expect(
        root({'a': 1}, name: name),
        contains('  Map<String, dynamic> toJson() =>\n'
            '      _\$VeryLongBusinessStatisticsOverviewToJson(this);\n'));
  });

  test('fetchJson reports failures without the url', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      final response = request.response;
      switch (request.uri.path) {
        case '/ok':
          response.write('{"a": 1}');
        case '/ftp':
          response
            ..statusCode = HttpStatus.found
            ..headers.set('location', 'ftp://h/x?token=SECRET');
        default:
          response.statusCode = HttpStatus.notFound;
      }
      response.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    expect(await fetchJson(Uri.parse('$base/ok')), '{"a": 1}');
    for (final url in ['$base/missing?token=SECRET', '$base/ftp', 'http://127.0.0.1:99999999/a']) {
      await expectLater(
          fetchJson(Uri.parse(url)),
          throwsA(isA<CliException>().having((e) => e.message, 'message',
              allOf(startsWith('请求失败'), isNot(contains('SECRET'))))),
          reason: url);
    }
  });

  group('command', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('bloc_model_test_');
      File(p.join(temp.path, 'pubspec.yaml')).writeAsStringSync(
          'name: shop\ndependencies:\n  flutter_bloc: any\n  json_annotation: any\n'
          'dev_dependencies:\n  build_runner: any\n  json_serializable: any\n');
    });
    tearDown(() => temp.deleteSync(recursive: true));

    File file(String path) => File(p.join(temp.path, path));
    String read(String path) => file(path).readAsStringSync();
    void write(String path, String content) => file(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(content);

    /// 写入内置 Bloc 模板的 lib/models/
    void writeTemplateModels() {
      for (final MapEntry(key: path, value: content) in projectTemplates['bloc']!.entries) {
        if (path.startsWith('lib/models/')) write(path, content);
      }
    }

    Map<String, String> snapshot() => {
          for (final f in temp.listSync(recursive: true).whereType<File>())
            p.relative(f.path, from: temp.path): f.readAsStringSync(),
        };

    final output = StringBuffer();
    setUp(output.clear);

    Future<bool> generateModel(
      String command, {
      bool Function(String)? confirm,
      Future<String> Function(Uri)? fetch,
      Future<bool> Function()? runBuildRunner,
    }) =>
        runZoned(
          () => runGenerateModel(
            FlutterProject.require(temp, {ProjectType.bloc}),
            CommandArgs.parse(command.split(' ')),
            confirm: confirm ?? (_) => fail('unexpected confirmation'),
            fetch: fetch ?? (_) => fail('unexpected request'),
            runBuildRunner: runBuildRunner,
          ),
          zoneSpecification:
              ZoneSpecification(print: (_, __, ___, line) => output.writeln(line)),
        );

    test('writes models, missing converters and exports', () async {
      writeTemplateModels();
      write('data/OrderDetail.json',
          '{"id": 1, "paidAt": 1700000000000, "items": [{"name": "x"}]}');
      final path = p.relative(file('data/OrderDetail.json').path);
      expect(await generateModel('model on order with $path'), isTrue);

      expect(read('lib/models/order/order_detail.dart'), contains('class OrderDetail {'));
      expect(read('lib/models/order/item.dart'), contains('class Item {'));
      expect(read('lib/models/converters/millis_timestamp_converter.dart'),
          contains('class MillisTimestampConverter implements JsonConverter<DateTime?, Object?>'));
      expect(
          read('lib/models/models.dart'),
          allOf(
            contains("export 'converters/int_bool_converter.dart';\n"
                "export 'converters/millis_timestamp_converter.dart';\n"
                "export 'converters/string_converter.dart';\n"),
            endsWith("\n\n// order\nexport 'order/item.dart';\n"
                "export 'order/order_detail.dart';\n"),
          ));
      expect(output.toString(),
          contains('dart run build_runner build --delete-conflicting-outputs'));

      // 再次生成相同内容不需要确认
      final before = snapshot();
      expect(await generateModel('model on order with $path'), isTrue);
      expect(snapshot(), before);
    });

    test('creates models.dart and standard converters in other projects', () async {
      write('a.json', '{"id": 1}');
      expect(await generateModel('model:cart with ${file('a.json').path}'), isTrue);
      expect(read('lib/models/cart/cart.dart'), contains('class Cart {'));
      expect(read('lib/models/converters/string_converter.dart'),
          projectTemplates['bloc']!['lib/models/converters/string_converter.dart']);
      expect(read('lib/models/models.dart'), '''
// 业务层统一 import 'package:shop/models/models.dart';
// 不要 export *.g.dart 文件；新增模型后记得在此追加 export。

// cart
export 'cart/cart.dart';

// converters
export 'converters/string_converter.dart';
''');
    });

    test('fetches from a url, unwraps it and runs build_runner after writing', () async {
      final requested = <Uri>[];
      var built = false;
      final ok = await generateModel(
        'model on order from https://example.com/api/orderDetail?token=abc',
        fetch: (url) async {
          requested.add(url);
          return '{"code": 0, "msg": "", "data": {"title": "x"}}';
        },
        runBuildRunner: () async {
          built = file('lib/models/order/order_detail.dart').existsSync();
          return false;
        },
      );
      expect(ok, isFalse, reason: 'build_runner failed');
      expect(built, isTrue);
      expect(requested, [Uri.parse('https://example.com/api/orderDetail?token=abc')]);
      expect(output.toString(), contains('BaseResponse'));
      expect(output.toString(), isNot(contains('delete-conflicting-outputs')));
    });

    test('reuses the existing User model and logs it', () async {
      writeTemplateModels();
      final user = read('lib/models/user/user.dart');
      write('a.json', '{"user": {"name": "x"}, "count": 1}');
      expect(await generateModel('model:account on account with ${file('a.json').path}'), isTrue);
      expect(
          read('lib/models/account/account.dart'),
          allOf(contains("import '../user/user.dart';\n"), contains('final User? user;')));
      expect(file('lib/models/account/user.dart').existsSync(), isFalse);
      expect(read('lib/models/user/user.dart'), user);
      expect(output.toString(), contains('复用已有的类 User'));

      // LoginRequest 只有 toJson，不能用在响应模型里
      write('b.json', '{"login_request": {"phone": "x"}}');
      expect(await generateModel('model:audit with ${file('b.json').path}'), isTrue);
      expect(file('lib/models/audit/audit_login_request.dart').existsSync(), isTrue);

      // 根模型与其他模块的类重名
      final before = snapshot();
      await expectLater(generateModel('model:user on account with ${file('a.json').path}'),
          throwsA(isA<CliException>()));
      expect(snapshot(), before);
    });

    test('regenerates only nested classes that no other model uses', () async {
      Future<bool> generate(String name, String json, {bool Function(String)? confirm}) {
        write('$name.json', json);
        return generateModel('model on order with ${file('$name.json').path}', confirm: confirm);
      }

      const item = 'lib/models/order/item.dart';
      expect(await generate('order', '{"items": [{"sku": "a"}], "address": {"city": "x"}}'), isTrue);
      final original = read(item);

      // 请求模型、同模块的其他模型都不改动 Order 的 Item
      expect(await generate('create_order_request', '{"items": [{"count": 1}]}'), isTrue);
      expect(read('lib/models/order/create_order_request_item.dart'), contains('final int count;'));
      for (final json in ['{"items": [{"count": 1}]}', '{"items": [{"count": 1}], "a": 1}']) {
        expect(await generate('refund', json, confirm: (_) => true), isTrue);
        expect(read(item), original);
      }
      expect(read('lib/models/order/refund.dart'), contains('final List<Item> items;'));

      // Address 只有 Order 使用，Item 还被 Refund 使用
      expect(
          await generate('order', '{"items": [{"sku2": "a"}], "address": {"street": "x"}}',
              confirm: (_) => true),
          isTrue);
      expect(read('lib/models/order/address.dart'), contains('final String street;'));
      expect(read(item), original);
    });

    test('running twice never takes over reused or shared classes', () async {
      Future<bool> generate(String target, String json) {
        write('a.json', json);
        return generateModel('model:$target with ${file('a.json').path}', confirm: (_) => true);
      }

      // 手写的、作为根模型生成的类：第一次复用，第二次也不能改写
      write('lib/models/trip/trip_common.dart',
          'class Station {\n  factory Station.fromJson(Map json) => throw 1;\n}\n');
      expect(await generate('widgetx on crate', '{"serial": "s", "color": "red"}'), isTrue);
      final widgetx = read('lib/models/crate/widgetx.dart');
      for (var i = 0; i < 2; i++) {
        expect(await generate('trip on trip', '{"id": 1, "station": {"name": "x"}}'), isTrue);
        expect(await generate('crate on crate', '{"widgetx": {"serial": "s"}}'), isTrue);
      }
      expect(file('lib/models/trip/station.dart').existsSync(), isFalse);
      expect(read('lib/models/crate/widgetx.dart'), widgetx);

      // 其他模型通过 models.dart 使用的嵌套类
      expect(await generate('pack on pack', '{"parcel": {"weight": 1}}'), isTrue);
      write('lib/models/depot/depot.dart',
          "import '../models.dart';\n\nint weigh(Parcel parcel) => parcel.weight;\n");
      expect(await generate('pack on pack', '{"parcel": {"size": 1}}'), isTrue);
      expect(read('lib/models/pack/parcel.dart'), contains('final int weight;'));
    });

    test('never overwrites other classes kept in a generated file', () async {
      write('a.json', '{"id": 1, "items": [{"sku": "a"}]}');
      final command = 'model:order with ${file('a.json').path}';
      expect(await generateModel(command), isTrue);
      const item = 'lib/models/order/item.dart', order = 'lib/models/order/order.dart';

      // 嵌套模型的文件：保留并复用
      write(item, '${read(item)}\nenum ItemKind { a, b }\n');
      final kept = read(item);
      write('a.json', '{"id": 1, "items": [{"sku2": "a"}]}');
      expect(await generateModel(command, confirm: (_) => true), isTrue);
      expect(read(item), kept);

      // 根模型的文件：拒绝重新生成
      final generated = read(order);
      for (final (code, name) in [
        ('class OrderSummary {}', 'class OrderSummary'),
        ('extension OrderX on Order {}', 'extension OrderX on Order'),
        ('const paid = 9;', 'const paid'),
        ('String label(Order order) => order.id;', 'String label'),
      ]) {
        write(order, '$generated\n$code\n');
        final before = snapshot();
        await expectLater(
            generateModel(command, confirm: (_) => true),
            throwsA(isA<CliException>()
                .having((e) => e.message, 'message', contains('$order 中还有 $name，'))));
        expect(snapshot(), before);
      }

      // 注释、导入和注解的参数不算
      write(order, generated.replaceFirst('@JsonSerializable()',
          '// note\n@JsonSerializable(converters: [StringConverter()])'));
      expect(await generateModel(command, confirm: (_) => true), isTrue);
      expect(read(order), generated);
    });

    test('a nested key written differently still updates the same file', () async {
      write('a.json', '{"id": 1, "address_2": {"city": "x"}}');
      final command = 'model:shop_info on shop with ${file('a.json').path}';
      expect(await generateModel(command), isTrue);
      write('a.json', '{"id": 1, "address2": {"street": "x"}}');
      expect(await generateModel(command, confirm: (_) => true), isTrue);
      expect(file('lib/models/shop/address2.dart').existsSync(), isFalse);
      expect(read('lib/models/shop/address_2.dart'),
          allOf(contains("part 'address_2.g.dart';"), contains('final String street;')));
      expect(read('lib/models/shop/shop_info.dart'), contains("import 'address_2.dart';"));
    });

    test('writes every key when build.yaml renames fields', () async {
      write('a.json', '{"nickName": "x", "age": 1}');
      for (final (option, explicit) in [('snake', true), ('none', false)]) {
        write('build.yaml', 'targets:\n  \$default:\n    builders:\n      json_serializable:\n'
            '        options:\n          field_rename: $option\n');
        expect(
            await generateModel('model:profile with ${file('a.json').path}', confirm: (_) => true),
            isTrue);
        final source = read('lib/models/profile/profile.dart');
        for (final key in ['nickName', 'age']) {
          expect(source.contains("name: '$key'"), explicit, reason: '$option $key');
        }
      }
    });

    test('request models reuse their own nested class that was edited by hand', () async {
      write('a.json', '{"device": {"name": "x"}}');
      final command = 'model:login_request on auth with ${file('a.json').path}';
      expect(await generateModel(command), isTrue);
      const device = 'lib/models/auth/login_request_device.dart';
      write(device, '${read(device)}\nenum DeviceKind { a, b }\n');
      write('a.json', '{"device": {"name": "x"}, "b": 1}');
      expect(await generateModel(command, confirm: (_) => true), isTrue);
      expect(file('lib/models/auth/login_request_device2.dart').existsSync(), isFalse);
      expect(read('lib/models/auth/login_request.dart'), contains('final LoginRequestDevice device;'));
    });

    test('does not replace a converter file that holds another class', () async {
      const path = 'lib/models/converters/timestamp_converter.dart';
      write(path, 'class MillisTimestampConverter {}\n');
      write('a.json', '{"created_at": 1700000000}');
      final before = snapshot();
      await expectLater(generateModel('model:a with ${file('a.json').path}'),
          throwsA(isA<CliException>().having((e) => e.message, 'message', contains(path))));
      expect(snapshot(), before);
    });

    test('writes nothing when overwriting is refused', () async {
      write('lib/models/cart/cart.dart', '// mine\n');
      write('a.json', '{"items": [{"id": 1}]}');
      final before = snapshot();
      final command = 'model:cart with ${file('a.json').path}';
      expect(
          await generateModel(command,
              confirm: (_) => false, runBuildRunner: () => fail('nothing was written')),
          isTrue);
      expect(snapshot(), before);

      expect(await generateModel(command, confirm: (_) => true), isTrue);
      expect(read('lib/models/cart/cart.dart'), contains('final List<Item> items;'));
    });

    test('reports invalid JSON by source and position without its content', () async {
      final before = snapshot();
      Object? error;
      try {
        await generateModel('model:a from https://example.com/a?token=abc',
            fetch: (_) async => '{\n  "phone": 13800000000 x\n}');
      } on CliException catch (e) {
        error = e;
      }
      expect('$error', 'https://example.com/a 不是合法的 JSON（第 2 行第 24 列）');
      expect(output.toString(), isEmpty);
      expect(snapshot(), before);
    });

    test('rejects bad arguments', () async {
      write('1.json', '{"a": 1}');
      final json = file('1.json').path;
      for (final command in [
        'model:a',
        'model:a with $json from https://example.com',
        'model:a from ftp://example.com/a.json',
        'model:a from example.com/a.json',
        'model:A with $json',
        'model with $json',
        'model from https://example.com',
        'model from https://example.com/users/12',
        'model:a with $json extra',
      ]) {
        await expectLater(generateModel(command), throwsFormatException, reason: command);
      }
      await expectLater(generateModel('model:a with ${file('missing.json').path}'),
          throwsA(isA<CliException>()));
    });
  });
}
