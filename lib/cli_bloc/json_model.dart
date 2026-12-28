/// JSON 示例 → json_serializable 模型源码（规范第 2、5、7、9 节），不读写文件。
library;

import 'bloc_project.dart';
import 'library_names.dart';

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
/// JSON 的内容不能生成模型时抛出 [BlocCliException]，[name] 不能用作类名时抛出 [FormatException]。
GeneratedModels generateModels(
  Object? json, {
  required String name,
  Map<String, ExistingClass> existing = const {},
  Set<String> files = const {},
  bool explicitNames = false,
}) {
  final rootClass = pascalCase(name);
  if (_coreTypes.contains(rootClass)) {
    throw FormatException('模型名 "$name" 对应的类 $rootClass 与 Dart 内置类型重名，请换一个名称');
  }
  // 两个同名类都从 models.dart 导出会编译失败
  if (existing[rootClass] case final e? when e.uri != '$name.dart') {
    throw BlocCliException('类 $rootClass 已存在（${e.uri}），请换一个模型名');
  }
  return _Generator(name, existing, files, explicitNames).run(json);
}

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

typedef _Json = Map<String, Object?>;

/// 字段类型。[initial] 为默认值的字面量，null 表示没有默认值、字段可空。
class _FieldType {
  const _FieldType(this.name, {this.initial, this.converter});

  final String name;
  final String? initial;
  final String? converter;
}

class _Field {
  const _Field(this.key, this.name, this.type, {this.optional = false});

  final String key;
  final String name;
  final _FieldType type;

  /// 请求模型中可以不传的字段。
  final bool optional;
}

class _Model {
  _Model(this.snake, this.shape);

  /// 小写蛇形名称，决定文件名。
  final String snake;

  /// 结构签名，见 [_Generator._shapeOf]。
  final String shape;

  final fields = <_Field>[];
  final imports = <String>{};
}

class _Generator {
  _Generator(this.name, this.existing, this.files, this.explicitNames)
      : isRequest = isRequestModel(name);

  final String name;
  final Map<String, ExistingClass> existing;
  final Set<String> files;
  final bool explicitNames;
  final bool isRequest;

  final _models = <String, _Model>{};
  final _converters = <String>{};
  final _notes = <String>{};

  GeneratedModels run(Object? json) {
    final samples = _unwrap(json);
    if (samples.every((s) => s.isEmpty)) {
      throw const BlocCliException('JSON 对象没有任何字段，无法生成模型');
    }
    _build(name, samples);
    if (libraryNames.contains(pascalCase(name))) {
      _notes.add('${pascalCase(name)} 与 Flutter、常用依赖或 Dart SDK 中的类重名，同时使用时会冲突，建议换一个模型名');
    }
    return GeneratedModels(
      [
        for (final MapEntry(key: className, value: model) in _models.entries)
          ModelFile(className, '${model.snake}.dart', _render(className, model)),
      ],
      _converters,
      _notes.toList(),
    );
  }

  /// 去掉接口响应的外层结构（BaseResponse、PageData、列表），返回模型对应的所有示例对象。
  List<_Json> _unwrap(Object? json) {
    var value = json;
    if (!isRequest) {
      if (value case {'code': _, 'data': final data}
          when value.containsKey('msg') || value.containsKey('message')) {
        _notes.add('外层是 BaseResponse，已按其中的 data 生成模型');
        value = data;
      }
      // 还有其他业务字段时（如购物车的 list、total、discount）不是分页结构
      if (value case {'list': final List<Object?> list, 'total': int _}
          when value.keys.every((key) => key is String && _pageKeys.contains(snakeCase(key)))) {
        _notes.add('外层是 PageData，已按 list 的元素生成模型');
        value = list;
      } else if (value case {'list': List<Object?> _, 'total': _}) {
        _notes.add('有 list 和 total，但还有其他业务字段，未按 PageData 拆开');
      }
    }
    final samples = value is List ? value : [value];
    if (samples.isEmpty) {
      throw const BlocCliException('列表为空，无法推断字段，请换成至少包含一个元素的 JSON');
    }
    if (samples.any((s) => s is! _Json)) {
      throw const BlocCliException('用于生成模型的内容不是 JSON 对象或对象列表');
    }
    return samples.cast<_Json>();
  }

  void _build(String snake, List<_Json> samples) {
    final model = _models[pascalCase(snake)] = _Model(snake, _shapeOf(samples));
    final used = <String>{};
    for (final MapEntry(:key, :value) in _merge(samples).entries) {
      final type = _fieldType(
          key, value, (objects, {required inList}) => _nested(key, objects, model, inList: inList));
      if (type.converter case final converter?) {
        _converters.add(converter);
        model.imports.add(
            existing[converter]?.uri ?? '../converters/${snakeCase(converter)}.dart');
      }
      final optional = isRequest && _isOptional(value, samples);
      model.fields.add(_Field(key, _fieldName(key, used), type, optional: optional));
    }
  }

  /// 嵌套对象的类名：依次尝试键名、父类名前缀，直到不与其他类冲突；结构相同的同名类共用。
  ///
  /// 请求模型只有 toJson，直接用父类名前缀，把不带前缀的名称留给响应模型。
  String _nested(String key, List<_Json> samples, _Model parent, {required bool inList}) {
    final word = inList ? _singular(snakeCase(key)) : snakeCase(key);
    final prefixed = '${parent.snake}_${word.isEmpty ? 'item' : word}';
    final shape = _shapeOf(samples);
    for (var i = isRequest ? 1 : 0;; i++) {
      var snake = switch (i) { 0 => word, 1 => prefixed, _ => '$prefixed$i' };
      final className = pascalCase(snake);
      if (!className.startsWith(RegExp('[A-Z]')) ||
          _coreTypes.contains(className) ||
          libraryNames.contains(className)) {
        continue;
      }
      final model = _models[className];
      if (model != null) {
        if (model.shape != shape || className == pascalCase(name)) continue;
        parent.imports.add('${model.snake}.dart');
        return className;
      }
      // owned 的文件重新生成（写入前会确认覆盖）
      final e = existing[className];
      if (e == null || !e.owned) {
        if (e != null && e.reusable) {
          _notes.add('复用已有的类 $className（${e.uri}），请确认字段一致');
          parent.imports.add(e.uri);
          return className;
        }
        if (e != null || files.contains('$snake.dart')) continue;
      } else {
        // 仍写入原来的文件：address_2 和 address2 的类名相同
        snake = e.uri.substring(0, e.uri.length - '.dart'.length);
      }
      parent.imports.add('$snake.dart');
      _build(snake, samples);
      return className;
    }
  }

  /// 按字段名和出现过的值推断类型，[nested] 返回嵌套对象的类名。
  _FieldType _fieldType(String key, List<Object?> samples, _Nested nested) {
    final values = samples.nonNulls.toList();
    bool all(bool Function(Object v) test) => values.isNotEmpty && values.every(test);
    bool digits(int count) => all((v) => v is int && v > 0 && '$v'.length == count);

    final word = snakeCase(key);
    // 请求模型按示例的类型原样发送，转成 String 会改变后端收到的类型
    if (!isRequest && RegExp(r'(^|_)id$').hasMatch(word) && all((v) => v is int || v is String)) {
      return const _FieldType('String', initial: "''", converter: 'StringConverter');
    }
    if (RegExp('^(is|has|can)_').hasMatch(word) && all((v) => v is int && (v == 0 || v == 1))) {
      return const _FieldType('bool', initial: 'false', converter: 'IntBoolConverter');
    }
    if (RegExp(r'(_at|_time|timestamp)$').hasMatch(word)) {
      if (digits(10)) return const _FieldType('DateTime', converter: 'TimestampConverter');
      if (digits(13)) return const _FieldType('DateTime', converter: 'MillisTimestampConverter');
    }

    final type = _valueType(values, nested);
    return _FieldType(type, initial: switch (type) {
      'String' => "''",
      'int' || 'double' => '0',
      'bool' => 'false',
      _ => type.startsWith('List<') ? '[]' : null,
    });
  }

  /// 能容纳所有 [values] 的类型；没有值或类型冲突时为 Object?。
  String _valueType(List<Object> values, _Nested nested, {bool inList = false}) {
    if (values.isEmpty) return 'Object?';
    if (values.every((v) => v is String)) return 'String';
    if (values.every((v) => v is bool)) return 'bool';
    if (values.every((v) => v is int)) return 'int';
    if (values.every((v) => v is num)) return 'double';
    if (values.every((v) => v is List)) {
      final items = [for (final list in values.cast<List<Object?>>()) ...list];
      final item =
          items.contains(null) ? 'Object?' : _valueType(items.cast(), nested, inList: true);
      return 'List<$item>';
    }
    if (values.every((v) => v is _Json)) {
      final objects = values.cast<_Json>();
      if (objects.every((o) => o.isEmpty)) return 'Map<String, dynamic>';
      return nested(objects, inList: inList);
    }
    return 'Object?';
  }

  /// 结构签名：键、类型和转换器都相同的对象得到相同的字符串。
  String _shapeOf(List<_Json> samples) {
    final fields = _merge(samples);
    final parts = <String>[];
    for (final key in fields.keys.toList()..sort()) {
      final type =
          _fieldType(key, fields[key]!, (objects, {required inList}) => _shapeOf(objects));
      final optional = isRequest && _isOptional(fields[key]!, samples);
      parts.add('${_quote(key)}: ${type.name} ${type.converter} $optional');
    }
    return '{${parts.join(', ')}}';
  }

  String _render(String className, _Model model) {
    final imports = model.imports.toList()..sort();
    final parameters = [for (final field in model.fields) _parameter(field)];
    final inline = '  const $className({${parameters.join(', ')}});';
    return [
      "import 'package:json_annotation/json_annotation.dart';",
      '',
      if (imports.isNotEmpty) ...[for (final uri in imports) "import '$uri';", ''],
      "part '${model.snake}.g.dart';",
      '',
      if (className != pascalCase(name)) nestedModelNote(pascalCase(name)),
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

  String _parameter(_Field field) {
    final _Field(:name, type: _FieldType(:initial)) = field;
    if (field.optional) return 'this.$name';
    if (isRequest || (name == 'id' && initial != null)) return 'required this.$name';
    if (initial == null) return 'this.$name';
    return 'this.$name = ${initial == '[]' ? 'const []' : initial}';
  }

  List<String> _declaration(_Field field) {
    final _Field(:key, :name, :type) = field;
    final arguments = [
      if (key != name || explicitNames) 'name: ${_quote(key)}',
      // 转换器自己处理 null，缺少该键时使用构造函数的默认值
      if (!isRequest && type.initial != null && type.converter == null)
        'defaultValue: ${type.initial}',
    ];
    // 时间转换器的类型是 DateTime?，字段不可空时 json_serializable 会忽略它
    final nullable = type.name != 'Object?' &&
        (field.optional || type.initial == null && (!isRequest || type.name == 'DateTime'));
    return [
      if (arguments.isNotEmpty) '  @JsonKey(${arguments.join(', ')})',
      if (type.converter case final converter?) '  @$converter()',
      '  final ${type.name}${nullable ? '?' : ''} $name;',
    ];
  }
}

typedef _Nested = String Function(List<_Json> objects, {required bool inList});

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

/// 有的示例缺少该键或值为 null，有的不是：发送时可以不传。[values] 为 [_merge] 的结果。
bool _isOptional(List<Object?> values, List<_Json> samples) =>
    values.nonNulls.isNotEmpty && values.nonNulls.length < samples.length;

/// 合并多个对象的键（保持首次出现的顺序），值为该键出现过的所有值。
Map<String, List<Object?>> _merge(List<_Json> samples) {
  final merged = <String, List<Object?>>{};
  for (final sample in samples) {
    for (final MapEntry(:key, :value) in sample.entries) {
      (merged[key] ??= []).add(value);
    }
  }
  return merged;
}

/// 键名对应的字段名；[used] 为同一个类中已用的字段名。
String _fieldName(String key, Set<String> used) {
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

/// 单引号字符串字面量。
String _quote(String value) {
  final escaped = value
      .replaceAllMapped(RegExp(r"[\\'$]"), (m) => '\\${m[0]}')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}
