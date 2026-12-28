/// 接口实体和业务模型的源码（规范第 8 节），写法与模板的 api_auth_entity.dart、auth_models.dart 一致。
library;

import '../cli_codegen/json_model.dart';
import '../cli_codegen/source_editor.dart';
import 'model_source.dart';

/// 业务模型 [className] 对应的接口实体：`Order` → `ApiOrderEntity`。
String entityClassName(String className) => 'Api${className}Entity';

/// 接口实体：字段与协议一一对应、全部可空，id 统一为 String，其余保持协议的类型。
///
/// [entityOf] 返回嵌套的业务模型对应的实体类名。
String renderEntity(
  String className,
  List<InferredField> fields, {
  required bool explicitNames,
  String Function(String className) entityOf = entityClassName,
}) {
  String type(FieldType type) => switch (type) {
        FieldType(conversion: Conversion.id) => 'String?',
        FieldType(conversion: != null) => 'int?',
        FieldType(name: 'Object?') => 'Object?',
        FieldType(isModel: true, :final base, :final depth) =>
          '${FieldType(entityOf(base), depth: depth).name}?',
        _ => '${type.name}?',
      };
  return _class('@JsonSerializable()\nclass $className', [
    _constructor(className, [for (final field in fields) 'this.${field.name}']),
    _arrow('  factory $className.fromJson(Map<String, dynamic> json) =>',
        '_\$${className}FromJson(json);'),
    [
      for (final field in fields)
        ..._declaration(field, type(field.type),
            explicitNames: explicitNames,
            fromJson: field.type.conversion == Conversion.id ? _fromJson[Conversion.id] : null),
    ].join('\n'),
    _arrow('  Map<String, dynamic> toJson() =>', '_\$${className}ToJson(this);'),
    if (fields.any((field) => field.type.conversion == Conversion.id))
      '  /// 后端可能返回 int 或 String\n'
          '  static String? _idFromJson(Object? value) => value?.toString();',
  ]);
}

/// 业务模型：不可变，字段有默认值，从实体 [entityClassName] 取值。
String renderModel(String className, List<InferredField> fields) {
  final entity = entityClassName(className);
  final factory = '  factory $className.fromEntity($entity? entity) => $className(';
  return _class('class $className', [
    _constructor(className, fields.map(_parameter)),
    [
      if (factory.length <= _lineWidth) factory else factory.replaceFirst('=> ', '=>\n      '),
      for (final field in fields) _argument(field),
      '      );',
    ].join('\n'),
    _arrow('  factory $className.fromJson(Map<String, dynamic> json) =>',
        '$className.fromEntity($entity.fromJson(json));'),
    [for (final field in fields) '  final ${_modelType(field.type)} ${field.name};'].join('\n'),
    for (final (conversion, name, milliseconds) in [
      (Conversion.seconds, '_fromSeconds', 'value * 1000'),
      (Conversion.millis, '_fromMillis', 'value'),
    ])
      if (fields.any((field) => field.type.conversion == conversion))
        '  static DateTime? $name(int? value) => value == null\n'
            '      ? null\n'
            '      : DateTime.fromMillisecondsSinceEpoch($milliseconds);',
  ]);
}

/// 不区分实体的业务模型：公开的字段与 [renderModel] 相同，由 json_serializable 直接解析 JSON。
String renderFlatModel(String className, List<InferredField> fields,
    {required bool explicitNames}) {
  return _class('@JsonSerializable(createToJson: false)\nclass $className', [
    _constructor(className, fields.map(_parameter)),
    _arrow('  factory $className.fromJson(Map<String, dynamic> json) =>',
        '_\$${className}FromJson(json);'),
    [
      for (final field in fields)
        ..._declaration(field, _modelType(field.type),
            explicitNames: explicitNames, fromJson: _fromJson[field.type.conversion]),
    ].join('\n'),
    for (final MapEntry(key: conversion, value: code) in _flatHelpers.entries)
      if (fields.any((field) => field.type.conversion == conversion)) code,
  ]);
}

/// `@JsonKey(fromJson: ...)` 使用的函数。
const _fromJson = {
  Conversion.id: '_idFromJson',
  Conversion.flag: '_boolFromJson',
  Conversion.seconds: '_secondsFromJson',
  Conversion.millis: '_millisFromJson',
};

final _flatHelpers = {
  Conversion.id: '  /// 后端可能返回 int 或 String\n'
      "  static String _idFromJson(Object? value) => value?.toString() ?? '';",
  Conversion.flag: '  static bool _boolFromJson(Object? value) =>\n'
      "      value == 1 || value == true || value == '1';",
  Conversion.seconds: _timeHelper('_secondsFromJson', 'seconds', 'seconds * 1000'),
  Conversion.millis: _timeHelper('_millisFromJson', 'millis', 'millis'),
};

String _timeHelper(String name, String variable, String milliseconds) => '''
  static DateTime? $name(Object? value) {
    final $variable = value is num ? value.toInt() : int.tryParse('\$value');
    return $variable == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch($milliseconds);
  }''';

/// 按生成的类 [cls] 中的字段重新生成的代码（build.yaml 改过 field_rename 时键名有两种写法），
/// 与 [cls] 不同的部分就是手动修改过的，见 [editedMember]。[isEntity] 区分实体和业务模型。
List<SourceClass> regenerate(SourceClass cls, {required bool isEntity}) {
  final isFlat = !isEntity && cls.header.contains('@JsonSerializable');
  final used = <String>{};
  final fields = [
    for (final field in existingFields(cls))
      // 字段名按键名重新得出，手动改过时与源码不同；没有键名的业务模型保持原样
      isEntity || isFlat
          ? InferredField(field.key, modelFieldName(field.key, used), field.type)
          : field,
  ];
  return [
    for (final explicitNames in [false, if (isEntity || isFlat) true])
      sourceClasses(isEntity
              ? renderEntity(cls.name, fields,
                  explicitNames: explicitNames, entityOf: (className) => className)
              : isFlat
                  ? renderFlatModel(cls.name, fields, explicitNames: explicitNames)
                  : renderModel(cls.name, fields))
          .single,
  ];
}

/// 类 [cls] 的字段；转换方式从 @JsonKey 或 fromEntity 中得出。从实体取值的业务模型没有键名，用字段名代替。
List<InferredField> existingFields(SourceClass cls) {
  final factory = [
    for (final member in cls.members)
      if (member.name == '${cls.name}.fromEntity') withoutComments(member.code),
  ].join();
  Conversion? conversionOf(String name) {
    bool uses(String value) => factory.contains(RegExp('\\b$name:\\s*$value'));
    if (uses('entity\\?\\.$name\\s*==\\s*1\\b')) return Conversion.flag;
    if (uses(r'_fromSeconds\(')) return Conversion.seconds;
    return uses(r'_fromMillis\(') ? Conversion.millis : null;
  }

  return [
    for (final (:key, :name, :type, :fromJson) in declaredFields(cls))
      InferredField(key ?? name, name, _parseType(type, fromJson ?? conversionOf(name))),
  ];
}

typedef DeclaredField = ({String? key, String name, String type, Conversion? fromJson});

/// 类 [cls] 中 `final 类型 名称;` 形式的字段，[DeclaredField.key] 为 @JsonKey 中写出的键名。
List<DeclaredField> declaredFields(SourceClass cls) => [
      for (final member in cls.members)
        if (_field.firstMatch(withoutComments(member.code)) case final m?)
          (
            key: switch (RegExp(r"\bname:\s*'((?:[^'\\]|\\.)*)'").firstMatch(m[1] ?? '')) {
              final name? => _unescape(name[1]!),
              null => null,
            },
            name: m[3]!,
            type: m[2]!.replaceAll(RegExp(r'\s+'), ' '),
            fromJson: _fromJson.keys
                .where((c) => RegExp('\\bfromJson:\\s*${_fromJson[c]}\\b').hasMatch(m[1] ?? ''))
                .firstOrNull,
          ),
    ];

final _field = RegExp(r'^(?:@JsonKey\(([\s\S]*)\)\s*)?final\s+([^=;]+?)\s+(\w+)\s*;$');

/// [dartString] 的逆过程，不含两端的引号。
String _unescape(String value) => value.replaceAllMapped(
    RegExp(r'\\([\s\S])'), (m) => switch (m[1]) { 'n' => '\n', 'r' => '\r', final c => c! });

FieldType _parseType(String declared, Conversion? conversion) {
  if (conversion != null) return FieldType.converted(conversion);
  var base = declared == 'Object?' ? declared : declared.replaceFirst(RegExp(r'\?$'), '');
  var depth = 0;
  while (base.startsWith('List<') && base.endsWith('>')) {
    base = base.substring('List<'.length, base.length - 1);
    depth++;
  }
  const builtIn = {'String', 'int', 'double', 'bool', 'Object?', 'Map<String, dynamic>'};
  return FieldType(base, depth: depth, isModel: !builtIn.contains(base));
}

/// [declaration] 为注解和 `class X`，成员 [groups] 之间空一行。
String _class(String declaration, List<String> groups) =>
    '$declaration {\n${groups.join('\n\n')}\n}';

String _constructor(String className, Iterable<String> parameters) {
  final inline = '  const $className({${parameters.join(', ')}});';
  if (inline.length <= _lineWidth) return inline;
  return [
    '  const $className({',
    for (final parameter in parameters) '    $parameter,',
    '  });',
  ].join('\n');
}

/// 业务模型的构造参数：只有 id 必传，没有默认值的字段可空。
///
/// 其他类型的 id 没有处理 null 的 fromJson，必传时缺少该键会解析失败。
String _parameter(InferredField field) {
  final InferredField(:name, type: FieldType(name: type, :initial)) = field;
  if (initial == null) return 'this.$name';
  if (name == 'id' && type == 'String') return 'required this.$name';
  return 'this.$name = ${initial == '[]' ? 'const []' : initial}';
}

/// 业务模型的字段类型：没有默认值的可空（嵌套对象、时间），与 Bloc 项目的模型一致。
String _modelType(FieldType type) =>
    type.initial == null && type.name != 'Object?' ? '${type.name}?' : type.name;

List<String> _declaration(InferredField field, String type,
    {required bool explicitNames, String? fromJson}) {
  final InferredField(:key, :name) = field;
  final arguments = [
    if (key != name || explicitNames) 'name: ${dartString(key)}',
    if (fromJson != null) 'fromJson: $fromJson',
  ];
  return [
    if (arguments.isNotEmpty) '  @JsonKey(${arguments.join(', ')})',
    '  final $type $name;',
  ];
}

/// fromEntity 中的一个参数。
String _argument(InferredField field) {
  final InferredField(:name, :type) = field;
  final value = 'entity?.$name';
  final expression = switch (type) {
    FieldType(conversion: Conversion.flag) => '$value == 1',
    FieldType(conversion: Conversion.seconds) => '_fromSeconds($value)',
    FieldType(conversion: Conversion.millis) => '_fromMillis($value)',
    FieldType(isModel: true, :final base, depth: 0) =>
      '$value == null ? null : $base.fromEntity($value)',
    FieldType(isModel: true, :final base, :final depth) =>
      '$value?.map(${_mapper(base, depth)}).toList() ?? const []',
    FieldType(initial: '[]') => '$value ?? const []',
    FieldType(:final initial?) => '$value ?? $initial',
    _ => value,
  };
  final line = '        $name: $expression,';
  if (line.length <= _lineWidth) return line;
  return type.isModel && type.depth == 0
      ? line.replaceFirst(' ? ', '\n            ? ').replaceFirst(' : ', '\n            : ')
      : line.replaceFirst(': ', ':\n            ');
}

/// 把 [depth] 层列表的元素从实体转成业务模型 [base] 的函数。
String _mapper(String base, int depth) =>
    depth == 1 ? '$base.fromEntity' : '(list) => list.map(${_mapper(base, depth - 1)}).toList()';

/// 与模板一致：dart format 的默认行宽。
const _lineWidth = 80;

String _arrow(String head, String body) {
  final line = '$head $body';
  return line.length <= _lineWidth ? line : '$head\n      $body';
}
