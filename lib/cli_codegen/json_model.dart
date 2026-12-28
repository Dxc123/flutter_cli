/// JSON 示例 → 模型：推断部分（字段类型、嵌套类、外层结构）由 Bloc 和 Riverpod 项目共用，
/// 见 [unwrapSamples]、[inferModels]、[inferFields]；[generateModels] 据此生成 Bloc 项目的
/// json_serializable 模型源码（规范第 2、5、7、9 节）。不读写文件。
library;

import 'flutter_project.dart';
import 'library_names.dart';
import 'source_editor.dart';

/// 生成的一个模型文件，一个类一个文件。
class ModelFile {
  const ModelFile(this.className, this.fileName, this.source);

  final String className;

  /// 如 user_detail.dart，不含目录。
  final String fileName;

  final String source;
}

/// [generateModels] 的结果。
class GeneratedModels {
  const GeneratedModels(this.files, this.converters, this.notes);

  /// 第一个是根模型，其后是嵌套模型。
  final List<ModelFile> files;

  /// 用到的转换器类名，如 StringConverter。
  final Set<String> converters;

  /// 需要告诉用户的处理结果（拆掉的外层结构、复用的类），不含 JSON 中的值。
  final List<String> notes;
}

/// 项目中已有的类：[uri] 为相对模型所在目录的导入路径，[reusable] 表示能直接作为嵌套类型，
/// [owned] 表示是当前模型上次生成的（见 [nestedModelNote]）、且没有其他模型引用的嵌套类，可以重新生成。
typedef ExistingClass = ({String uri, bool reusable, bool owned});

/// 嵌套模型的文档注释，重新生成时用来区分“上次生成的”和“复用的”类。
String nestedModelNote(String rootClass) => '/// $rootClass 的嵌套模型';

/// 请求模型：名称以 _request 结尾，只需要 toJson。
bool isRequestModel(String name) => name.endsWith('_request');

/// 根据 [json]（jsonDecode 的结果）生成名为 [name]（小写蛇形）的模型及其嵌套模型。
///
/// [existing] 为项目已有的类（类名 → 位置），嵌套类与其重名时优先复用。
/// [files] 为模型所在目录已有的文件名，嵌套类不会写入其中不属于当前模型的文件。
/// [explicitNames] 为 true 时每个字段都写出键名，用于 build.yaml 设置了 field_rename 的项目。
/// JSON 的内容不能生成模型时抛出 [CliException]，[name] 不能用作类名时抛出 [FormatException]。
GeneratedModels generateModels(
  Object? json, {
  required String name,
  Map<String, ExistingClass> existing = const {},
  Set<String> files = const {},
  bool explicitNames = false,
}) {
  final rootClass = checkModelClass(name);
  // 两个同名类都从 models.dart 导出会编译失败
  if (existing[rootClass] case final e? when e.uri != '$name.dart') {
    throw CliException('类 $rootClass 已存在（${e.uri}），请换一个模型名');
  }

  final isRequest = isRequestModel(name);
  final (samples, wrappers) = unwrapSamples(json, isRequest: isRequest);
  final notes = {
    for (final wrapper in wrappers)
      switch (wrapper) {
        Wrapper.envelope => '外层是 BaseResponse，已按其中的 data 生成模型',
        Wrapper.page => '外层是 PageData，已按 list 的元素生成模型',
        Wrapper.notPage => '有 list 和 total，但还有其他业务字段，未按 PageData 拆开',
      },
  };
  final models =
      inferModels(name, samples, isRequest: isRequest, resolve: (className, snake, _, __) {
    final e = existing[className];
    if (e == null) return files.contains('$snake.dart') ? null : (reuse: false, snake: snake);
    // owned 的文件重新生成（写入前会确认覆盖），仍写入原来的文件：address_2 和 address2 的类名相同
    if (e.owned) return (reuse: false, snake: e.uri.substring(0, e.uri.length - '.dart'.length));
    if (!e.reusable) return null;
    notes.add('复用已有的类 $className（${e.uri}），请确认字段一致');
    return (reuse: true, snake: snake);
  });
  if (libraryNameWarning(rootClass) case final warning?) notes.add(warning);

  final renderer =
      _Renderer(rootClass, models, existing, isRequest: isRequest, explicitNames: explicitNames);
  return GeneratedModels(
    [
      for (final model in models.values)
        ModelFile(model.className, '${model.snake}.dart', renderer.render(model)),
    ],
    _converters(models, rootClass),
    notes.toList(),
  );
}

/// [models] 用到的转换器，按 [className] 的字段顺序、遇到嵌套模型时先处理它的字段。
Set<String> _converters(Map<String, InferredModel> models, String className) {
  final converters = <String>{};
  final visited = <String>{};
  void visit(String className) {
    final model = models[className];
    if (model == null || !visited.add(className)) return;
    for (final InferredField(:type) in model.fields) {
      if (type.isModel) visit(type.base);
      if (type.conversion case final conversion?) converters.add(conversion.converter);
    }
  }

  visit(className);
  return converters;
}

/// 模型 [name]（小写蛇形）的类名，与 Dart 内置类型重名时抛出 [FormatException]。
String checkModelClass(String name) {
  final className = pascalCase(name);
  if (_coreTypes.contains(className)) {
    throw FormatException('模型名 "$name" 对应的类 $className 与 Dart 内置类型重名，请换一个名称');
  }
  return className;
}

/// 根模型的类名与常用库中的类重名时的提示，没有重名时为 null；[reserved] 同 [inferModels]。
String? libraryNameWarning(String rootClass, {Set<String>? reserved}) => (reserved ?? libraryNames)
        .contains(rootClass)
    ? '$rootClass 与 Flutter、常用依赖或 Dart SDK 中的类重名，同时使用时会冲突，建议换一个模型名'
    : null;

/// 与这些类型重名的嵌套类会让模型文件或引用它的页面无法编译。
const _coreTypes = {
  'List', 'Map', 'String', 'Object', 'Type', 'Function', 'Set', 'DateTime', 'Duration', //
  'Enum', 'Record', 'Future', 'Stream', 'Iterable', 'Iterator', 'Symbol', 'Uri', 'Error',
  'Exception', 'Null', 'Never', 'JsonKey', 'JsonValue', 'JsonEnum', 'JsonSerializable',
  'JsonConverter',
};

/// 不能用作字段名：Object 的成员、模型自带的方法，以及会遮住类型的内置类型名。
const _reservedMembers = {
  'toJson', 'fromJson', 'hashCode', 'runtimeType', 'toString', 'noSuchMethod', //
  'int', 'double', 'bool', 'num',
};

/// 按后缀规则推不出单数的常见词。
const _irregularSingulars = {
  'children': 'child', 'movies': 'movie', 'cookies': 'cookie', 'menus': 'menu', 'skus': 'sku', //
  'goods': 'goods', 'news': 'news', 'series': 'series',
};

typedef JsonObject = Map<String, Object?>;

/// 字段的值从协议格式到 Dart 类型 [type] 的转换，[converter] 为 Bloc 项目中对应的转换器类。
enum Conversion {
  /// 可能是 int 或 String 的 id
  id('String', 'StringConverter'),

  /// 0/1
  flag('bool', 'IntBoolConverter'),

  /// 秒级时间戳
  seconds('DateTime', 'TimestampConverter'),

  /// 毫秒级时间戳
  millis('DateTime', 'MillisTimestampConverter');

  const Conversion(this.type, this.converter);

  final String type;
  final String converter;
}

/// 字段的 Dart 类型：[depth] 层 List 包着 [base]。
class FieldType {
  const FieldType(this.base, {this.depth = 0, this.isModel = false}) : conversion = null;

  FieldType.converted(Conversion this.conversion)
      : base = conversion.type,
        depth = 0,
        isModel = false;

  /// 如 String、Object?、OrderItem。
  final String base;

  final int depth;

  /// [base] 是嵌套对象对应的类。
  final bool isModel;

  final Conversion? conversion;

  /// 如 `List<OrderItem>`。
  String get name => '${'List<' * depth}$base${'>' * depth}';

  /// 默认值的字面量，null 表示没有默认值、字段可空。
  String? get initial => depth > 0
      ? '[]'
      : switch (base) {
          'String' => "''",
          'int' || 'double' => '0',
          'bool' => 'false',
          _ => null,
        };
}

/// 推断出的一个字段。
class InferredField {
  const InferredField(this.key, this.name, this.type, {this.optional = false});

  /// JSON 中的键。
  final String key;

  /// Dart 字段名。
  final String name;

  final FieldType type;

  /// 有的示例缺少该键或值为 null，有的不是：请求中可以不传。
  final bool optional;
}

/// 推断出的一个类。
class InferredModel {
  InferredModel._(this.snake, this._shape);

  /// 小写蛇形名称，如 order_item。
  final String snake;

  /// 结构签名，见 [_shapeOf]。
  final String _shape;

  final fields = <InferredField>[];

  String get className => pascalCase(snake);
}

/// JSON 的外层结构。
enum Wrapper {
  /// 统一响应：code、msg、data
  envelope,

  /// 分页：list、total
  page,

  /// 有 list 和 total，但还有其他业务字段，没有拆开
  notPage,
}

/// 去掉接口响应的外层结构（统一响应、分页、列表），返回模型对应的所有示例对象和识别出的外层结构。
///
/// 请求没有外层结构，只处理列表。得不到有字段的对象时抛出 [CliException]。
(List<JsonObject>, List<Wrapper>) unwrapSamples(Object? json, {required bool isRequest}) {
  final wrappers = <Wrapper>[];
  var value = json;
  if (!isRequest) {
    if (value case {'code': _, 'data': final data}
        when value.containsKey('msg') || value.containsKey('message')) {
      wrappers.add(Wrapper.envelope);
      value = data;
    }
    // 还有其他业务字段时（如购物车的 list、total、discount）不是分页结构
    if (value case {'list': final List<Object?> list, 'total': int _}
        when value.keys.every((key) => key is String && _pageKeys.contains(snakeCase(key)))) {
      wrappers.add(Wrapper.page);
      value = list;
    } else if (value case {'list': List<Object?> _, 'total': _}) {
      wrappers.add(Wrapper.notPage);
    }
  }
  final samples = value is List ? value : [value];
  if (samples.isEmpty) {
    throw const CliException('列表为空，无法推断字段，请换成至少包含一个元素的 JSON');
  }
  if (samples.any((s) => s is! JsonObject)) {
    throw const CliException('用于生成模型的内容不是 JSON 对象或对象列表');
  }
  final objects = samples.cast<JsonObject>();
  if (objects.every((s) => s.isEmpty)) {
    throw const CliException('JSON 对象没有任何字段，无法生成模型');
  }
  return (objects, wrappers);
}

/// 嵌套类名的用法：[reuse] 为 true 时复用已有的类，否则生成小写蛇形名称为 [snake] 的类。
typedef NestedUse = ({bool reuse, String snake});

/// 按项目中已有的类决定类名 [className]（小写蛇形 [snake]）怎样用于 [parent] 的嵌套对象 [samples]，
/// 返回 null 时换下一个候选名称。
typedef ResolveNested = NestedUse? Function(
    String className, String snake, InferredModel parent, List<JsonObject> samples);

/// 类 [parent] 现在的源码中，键 [key] 对应的嵌套类名，没有时为 null。
typedef CurrentClass = String? Function(String parent, String key);

/// 根据 [samples] 推断名为 [name]（小写蛇形）的模型及其嵌套模型，返回类名 → 模型，第一个是根模型。
///
/// 请求模型不转换 id，嵌套类名都带父类名前缀，把不带前缀的名称留给响应模型。
/// 嵌套类名避开 [reserved]（默认为 [libraryNames]），优先使用 [currentClass] 返回的类名。
Map<String, InferredModel> inferModels(
  String name,
  List<JsonObject> samples, {
  required bool isRequest,
  required ResolveNested resolve,
  Set<String>? reserved,
  CurrentClass? currentClass,
}) {
  // 请求模型按示例的类型原样发送，转成 String 会改变后端收到的类型
  final conversions = {
    for (final conversion in Conversion.values)
      if (!isRequest || conversion != Conversion.id) conversion,
  };
  final inference = _ModelInference(
      name, conversions, isRequest, resolve, reserved ?? libraryNames, currentClass);
  return (inference.._build(name, samples))._models;
}

class _ModelInference {
  _ModelInference(this.name, this.conversions, this.isRequest, this.resolve, this.reserved,
      this.currentClass);

  final String name;
  final Set<Conversion> conversions;
  final bool isRequest;
  final ResolveNested resolve;
  final Set<String> reserved;
  final CurrentClass? currentClass;

  final _models = <String, InferredModel>{};

  void _build(String snake, List<JsonObject> samples) {
    final model = InferredModel._(snake, _shapeOf(samples, conversions));
    _models[model.className] = model;
    model.fields.addAll(inferFields(samples,
        conversions: conversions,
        nested: (key, objects, {required inList}) => _nested(key, objects, model, inList: inList)));
  }

  /// 嵌套对象的类名：依次尝试现在的类名、键名、父类名前缀，直到不与其他类冲突；结构相同的同名类共用。
  String _nested(String key, List<JsonObject> samples, InferredModel parent,
      {required bool inList}) {
    final word = inList ? _singular(snakeCase(key)) : snakeCase(key);
    final prefixed = '${parent.snake}_${word.isEmpty ? 'item' : word}';
    final shape = _shapeOf(samples, conversions);
    final current = currentClass?.call(parent.className, key);
    for (var i = current != null ? -1 : (isRequest ? 1 : 0);; i++) {
      final snake = switch (i) {
        -1 => snakeCase(current!),
        0 => word,
        1 => prefixed,
        _ => '$prefixed$i',
      };
      final className = pascalCase(snake);
      if (!className.startsWith(RegExp('[A-Z]')) ||
          _coreTypes.contains(className) ||
          reserved.contains(className)) {
        continue;
      }
      if (_models[className] case final model?) {
        if (model._shape != shape || className == pascalCase(name)) continue;
        return className;
      }
      final use = resolve(className, snake, parent, samples);
      if (use == null) continue;
      if (!use.reuse) _build(use.snake, samples);
      return className;
    }
  }
}

/// 嵌套对象 [objects]（键为 [key]）的类名；[inList] 表示它们是列表的元素。
typedef NestedClass = String Function(String key, List<JsonObject> objects, {required bool inList});

/// 合并 [samples] 的键，按键名和出现过的值推断每个字段的类型。
///
/// [conversions] 为允许的转换：没有列出的保持 JSON 中的类型。
List<InferredField> inferFields(
  List<JsonObject> samples, {
  required Set<Conversion> conversions,
  required NestedClass nested,
}) {
  final used = <String>{};
  return [
    for (final MapEntry(:key, :value) in _merge(samples).entries)
      InferredField(key, modelFieldName(key, used), _fieldType(key, value, conversions, nested),
          optional: value.nonNulls.isNotEmpty && value.nonNulls.length < samples.length),
  ];
}

/// 按字段名和出现过的值推断类型。
FieldType _fieldType(
    String key, List<Object?> samples, Set<Conversion> conversions, NestedClass nested) {
  final values = samples.nonNulls.toList();
  final conversion = inferConversion(key, values, conversions);
  return conversion == null ? _valueType(key, values, nested) : FieldType.converted(conversion);
}

/// 按键名 [key] 和它的所有非空值 [values] 从 [conversions] 中选出需要的转换，不需要时为 null。
Conversion? inferConversion(String key, List<Object> values, Set<Conversion> conversions) {
  bool all(bool Function(Object v) test) => values.isNotEmpty && values.every(test);
  bool digits(int count) => all((v) => v is int && v > 0 && '$v'.length == count);

  final word = snakeCase(key);
  return <Conversion?>[
    if (RegExp(r'(^|_)id$').hasMatch(word) && all((v) => v is int || v is String)) Conversion.id,
    if (RegExp('^(is|has|can)_').hasMatch(word) && all((v) => v is int && (v == 0 || v == 1)))
      Conversion.flag,
    if (RegExp(r'(_at|_time|timestamp)$').hasMatch(word)) ...[
      if (digits(10)) Conversion.seconds,
      if (digits(13)) Conversion.millis,
    ],
  ].firstWhere(conversions.contains, orElse: () => null);
}

/// 能容纳所有 [values] 的类型；没有值或类型冲突时为 Object?。
FieldType _valueType(String key, List<Object> values, NestedClass nested, {bool inList = false}) {
  if (values.isEmpty) return const FieldType('Object?');
  if (values.every((v) => v is String)) return const FieldType('String');
  if (values.every((v) => v is bool)) return const FieldType('bool');
  if (values.every((v) => v is int)) return const FieldType('int');
  if (values.every((v) => v is num)) return const FieldType('double');
  if (values.every((v) => v is List)) {
    final items = [for (final list in values.cast<List<Object?>>()) ...list];
    if (items.contains(null)) return const FieldType('Object?', depth: 1);
    final item = _valueType(key, items.cast(), nested, inList: true);
    return FieldType(item.base, depth: item.depth + 1, isModel: item.isModel);
  }
  if (values.every((v) => v is JsonObject)) {
    final objects = values.cast<JsonObject>();
    if (objects.every((o) => o.isEmpty)) return const FieldType('Map<String, dynamic>');
    return FieldType(nested(key, objects, inList: inList), isModel: true);
  }
  return const FieldType('Object?');
}

/// 结构签名：键、类型和转换都相同的对象得到相同的字符串。
String _shapeOf(List<JsonObject> samples, Set<Conversion> conversions) {
  final fields = inferFields(samples,
      conversions: conversions,
      nested: (key, objects, {required inList}) => _shapeOf(objects, conversions))
    ..sort((a, b) => a.key.compareTo(b.key));
  return '{${[
    for (final InferredField(:key, :type, :optional) in fields)
      '${dartString(key)}: ${type.name} ${type.conversion} $optional',
  ].join(', ')}}';
}

/// Bloc 项目的模型源码。
class _Renderer {
  _Renderer(this.rootClass, this.models, this.existing,
      {required this.isRequest, required this.explicitNames});

  final String rootClass;
  final Map<String, InferredModel> models;
  final Map<String, ExistingClass> existing;
  final bool isRequest;
  final bool explicitNames;

  /// [model] 用到的转换器和嵌套模型的导入路径。
  List<String> _imports(InferredModel model) => {
        for (final InferredField(:type) in model.fields) ...[
          if (type.conversion?.converter case final converter?)
            existing[converter]?.uri ?? '../converters/${snakeCase(converter)}.dart',
          if (type.isModel)
            if (models[type.base] case final nested?)
              '${nested.snake}.dart'
            else
              existing[type.base]!.uri,
        ],
      }.toList()
        ..sort();

  String render(InferredModel model) {
    final className = model.className;
    final imports = _imports(model);
    final parameters = [for (final field in model.fields) _parameter(field)];
    final inline = '  const $className({${parameters.join(', ')}});';
    return [
      "import 'package:json_annotation/json_annotation.dart';",
      '',
      if (imports.isNotEmpty) ...[for (final uri in imports) "import '$uri';", ''],
      "part '${model.snake}.g.dart';",
      '',
      if (className != rootClass) nestedModelNote(rootClass),
      isRequest ? '@JsonSerializable(createFactory: false)' : '@JsonSerializable()',
      'class $className {',
      if (inline.length <= _lineWidth)
        inline
      else ...[
        '  const $className({',
        for (final parameter in parameters) '    $parameter,',
        '  });',
      ],
      for (final field in model.fields) ...['', ..._declaration(field)],
      if (!isRequest) ...[
        '',
        _arrow('  factory $className.fromJson(Map<String, dynamic> json) =>',
            '_\$${className}FromJson(json);'),
      ],
      '',
      _arrow('  Map<String, dynamic> toJson() =>', '_\$${className}ToJson(this);'),
      '}',
      '',
    ].join('\n');
  }

  String _parameter(InferredField field) {
    final InferredField(:name, type: FieldType(:initial)) = field;
    if (isRequest && field.optional) return 'this.$name';
    if (isRequest || (name == 'id' && initial != null)) return 'required this.$name';
    if (initial == null) return 'this.$name';
    return 'this.$name = ${initial == '[]' ? 'const []' : initial}';
  }

  List<String> _declaration(InferredField field) {
    final InferredField(:key, :name, :type) = field;
    final conversion = type.conversion;
    final arguments = [
      if (key != name || explicitNames) 'name: ${dartString(key)}',
      // 转换器自己处理 null，缺少该键时使用构造函数的默认值
      if (!isRequest && type.initial != null && conversion == null) 'defaultValue: ${type.initial}',
    ];
    // 时间转换器的类型是 DateTime?，字段不可空时 json_serializable 会忽略它
    final nullable = type.name != 'Object?' &&
        (isRequest && field.optional ||
            type.initial == null && (!isRequest || type.name == 'DateTime'));
    return [
      if (arguments.isNotEmpty) '  @JsonKey(${arguments.join(', ')})',
      if (conversion != null) '  @${conversion.converter}()',
      '  final ${type.name}${nullable ? '?' : ''} $name;',
    ];
  }
}

/// 与模板一致：dart format 的默认行宽。
const _lineWidth = 80;

String _arrow(String head, String body) {
  final line = '$head $body';
  return line.length <= _lineWidth ? line : '$head\n      $body';
}

/// 分页结构（PageData）的常见字段（小写蛇形），含 MyBatis PageHelper、Laravel 等的写法。
const _pageKeys = {
  'list', 'total', 'total_count', 'page', 'page_no', 'page_num', 'page_index', 'current', //
  'current_page', 'page_size', 'per_page', 'size', 'limit', 'offset', 'pages', 'page_count',
  'total_page', 'total_pages', 'has_more', 'has_next', 'has_next_page', 'has_previous_page',
  'has_prev', 'next_page', 'prev_page', 'pre_page', 'first_page', 'last_page', 'is_first_page',
  'is_last_page', 'start_row', 'end_row', 'from', 'to', 'cursor', 'next_cursor',
  'navigate_pages', 'navigatepage_nums', 'navigate_first_page', 'navigate_last_page',
};

/// 合并多个对象的键（保持首次出现的顺序），值为该键出现过的所有值。
Map<String, List<Object?>> _merge(List<JsonObject> samples) {
  final merged = <String, List<Object?>>{};
  for (final sample in samples) {
    for (final MapEntry(:key, :value) in sample.entries) {
      (merged[key] ??= []).add(value);
    }
  }
  return merged;
}

/// 键名对应的字段名；[used] 为同一个类中已用的字段名。
String modelFieldName(String key, Set<String> used) {
  var name = camelCase(snakeCase(key));
  if (name.isEmpty) name = 'field';
  if (name.startsWith(RegExp('[0-9]'))) name = 'value$name';
  if (dartReservedWords.contains(name) || _reservedMembers.contains(name)) name = '${name}Value';
  var unique = name;
  for (var i = 2; !used.add(unique); i++) {
    unique = '$name$i';
  }
  return unique;
}

/// 列表键名（小写蛇形）的单数，用作元素的类名；拿不准时原样返回。
///
/// user_list 这类以 _list 结尾的键取前面的部分。
String _singular(String word) {
  final base = word.replaceFirst(RegExp(r'_list$'), '');
  final start = base.lastIndexOf('_') + 1;
  return base.substring(0, start) + _singularWord(base.substring(start));
}

String _singularWord(String word) {
  if (_irregularSingulars[word] case final singular?) return singular;
  String drop(int count) => word.substring(0, word.length - count);
  if (RegExp(r'.{2}ies$').hasMatch(word)) return '${drop(3)}y';
  if (RegExp(r'(ss|x|ch|sh|tus|nus)es$').hasMatch(word)) return drop(2);
  if (RegExp(r'[^sui]s$').hasMatch(word) && !word.endsWith('oes')) return drop(1);
  return word;
}
