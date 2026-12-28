/// 入参模型（规范第 8 节）：`ApiRequest` + 按字母排序的字段名 + `Model`，字段组合相同的接口共用一个。
library;

import 'package:path/path.dart' as p;

import '../cli_codegen/change_set.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/json_source.dart';
import '../cli_codegen/source_editor.dart';

const requestModelsPath = 'lib/core/models/api_request_models.dart';
const modelsIndexPath = 'lib/core/models/index.dart';
const apiIndexPath = 'lib/core/api/index.dart';

/// 入参模型的一个字段。
class RequestField {
  const RequestField(this.name, this.type, {this.key, this.optional = false});

  /// Dart 字段名，如 pageSize。
  final String name;

  /// 不含可空标记的类型，如 int。
  final String type;

  /// 协议中的字段名，如 page_size；null 表示按项目已有的写法推断。
  final String? key;

  /// 可以不传；为 null 时不下发。
  final bool optional;

  /// 字段声明的类型，如 `int?`。
  String get declaredType => optional && type != 'Object?' ? '$type?' : type;
}

/// `{page, pageSize}` → `ApiRequestPagePageSizeModel`。
String requestClassName(Iterable<String> fieldNames) {
  final names = [for (final name in fieldNames) name[0].toUpperCase() + name.substring(1)]..sort();
  return 'ApiRequest${names.join()}Model';
}

/// 在 [changes] 中准备好字段为 [fields] 的入参模型，返回类名；已有字段一致的同名类时直接复用。
///
/// 同名类的字段类型或必填要求不同时抛出 [CliException]：类名由字段决定，无法换名。[parseInt] 为 true
/// 时允许已有的字段是 int，由 [requestArgument] 转换。
String ensureRequestModel(ChangeSet changes, List<RequestField> fields, {bool parseInt = false}) {
  final className = requestClassName(fields.map((f) => f.name));
  final source = changes.read(requestModelsPath);
  if (source != null && classBody(source, className) != null) {
    for (final field in fields) {
      _checkField(source, className, field, parseInt: parseInt);
    }
    _exportRequestModels(changes);
    return className;
  }

  // 没有 part 的文件手写 toJson（不经过 build_runner）
  final part = RegExp(r'''^part\s+['"]api_request_models\.g\.dart['"]''', multiLine: true);
  final code = renderRequestModel(
    className,
    _withKeys(fields, source ?? '', renamed: usesFieldRename(changes.project)),
    generated: source == null || part.hasMatch(source),
    explicitNames: usesFieldRename(changes.project),
  );
  if (source == null) {
    changes.create(
        requestModelsPath,
        "import 'package:json_annotation/json_annotation.dart';\n\n"
        "part 'api_request_models.g.dart';\n\n"
        '/// 入参模型：ApiRequest + 字段名按字母排序拼接 + Model，同样字段组合的接口共用\n$code');
  } else {
    changes.edit(requestModelsPath, (s) => '${s.trimRight()}\n\n$code', manualStep: '');
  }
  _exportRequestModels(changes);
  return className;
}

/// DataSource 通过统一导出文件使用入参模型；有的项目由 core/api/index.dart 导出。
void _exportRequestModels(ChangeSet changes) {
  if (!apiExportsRequestModels(changes)) {
    exportFromIndex(changes, modelsIndexPath, p.posix.basename(requestModelsPath));
  }
}

bool apiExportsRequestModels(ChangeSet changes) => parseDirectives(changes.read(apiIndexPath) ?? '')
    .any((d) => d.keyword == 'export' && p.posix.basename(d.uri) == p.posix.basename(requestModelsPath));

/// [changes] 是否改动了需要执行 build_runner 的入参模型。
bool requestModelsNeedBuild(ChangeSet changes) =>
    changes.contents[requestModelsPath]?.contains('api_request_models.g.dart') ?? false;

/// 补全键名：build.yaml 设置了 field_rename 时（[renamed]）写了键名的字段必须显式声明，没写的由它转换；
/// 否则没写的与 [source] 中已有的键一致，用小写蛇形或与字段同名。
List<RequestField> _withKeys(List<RequestField> fields, String source, {required bool renamed}) {
  if (renamed) return fields;
  // @JsonKey(name: 'page_size') 或手写 toJson 中的 'page_size': pageSize
  final snake = RegExp(r'''\bname:\s*(['"])[a-z0-9]+_[a-z0-9_]+\1|(['"])[a-z0-9]+_[a-z0-9_]+\2\s*:''')
      .hasMatch(source);
  return [
    for (final f in fields)
      RequestField(f.name, f.type,
          key: f.key ?? (snake ? snakeCase(f.name) : f.name), optional: f.optional),
  ];
}

void _checkField(String source, String className, RequestField field, {required bool parseInt}) {
  final type = _declaredType(source, className, field.name);
  // 声明为 Object? 时可以传任何类型
  if (type == null || type == 'Object?' || type == 'dynamic' || type == field.declaredType) return;
  if (type == '${field.type}?') return; // 已有的字段可空，传非空值没有问题
  if (parseInt && field.type == 'String' && _isInt(type)) return;
  throw CliException('$requestModelsPath 中已有 $className，但 ${field.name} 的类型是 $type，'
      '与要生成的 ${field.declaredType} 不同。类名由字段组合决定，请先统一字段类型');
}

/// 构造已有的入参模型 [className] 时传入 [field] 的代码，[value] 为与 [field] 类型相同的表达式：
/// `id: id`，或已有的字段是 int 时 `id: int.parse(id)`。
String requestArgument(String source, String className, RequestField field, String value) {
  final type = _declaredType(source, className, field.name);
  final parsed = field.type == 'String' && type != null && _isInt(type);
  return '${_existingName(source, className, field.name)}: ${parsed ? 'int.parse($value)' : value}';
}

bool _isInt(String type) => type == 'int' || type == 'int?';

/// [className] 中 [field] 的字段名；为 obfuscate 标记过时是 `v_id_v`。
String _existingName(String source, String className, String field) =>
    classHasMember(source, className, 'v_${field}_v') ? 'v_${field}_v' : field;

/// [className] 中 [field] 声明的类型，没有该字段时返回 null。
String? _declaredType(String source, String className, String field) {
  final name = _existingName(source, className, field);
  final declaration = memberDeclaration(source, className, name);
  return declaration == null
      ? null
      : RegExp('^(?:final )?(.+?) $name\$').firstMatch(_withoutAnnotations(declaration))?[1];
}

String _withoutAnnotations(String declaration) =>
    declaration.replaceAll(RegExp(r'@[\w.]+(?:\((?:[^()]|\([^()]*\))*\))? ?'), '');

/// 入参模型的源码（末尾带换行）。[generated] 为 false 时手写 toJson，不使用 json_serializable。
///
/// [explicitNames] 为 true 时与字段同名的键也写出来（build.yaml 设置了 field_rename）。
String renderRequestModel(
  String className,
  List<RequestField> fields, {
  bool generated = true,
  bool explicitNames = false,
}) {
  final parameters = [
    for (final f in fields) '${f.optional ? '' : 'required '}this.${f.name}',
  ];
  final inline = '  const $className({${parameters.join(', ')}});';
  final toJson = '  Map<String, dynamic> toJson() => _\$${className}ToJson(this);';
  return [
    if (generated) '@JsonSerializable(createFactory: false)',
    'class $className {',
    if (inline.length <= 80)
      inline
    else ...[
      '  const $className({',
      for (final parameter in parameters) '    $parameter,',
      '  });',
    ],
    '',
    for (final f in fields) ...[
      if (f.key case final key? when generated && (key != f.name || explicitNames))
        '  @JsonKey(name: ${dartString(key)})',
      '  final ${f.declaredType} ${f.name};',
    ],
    '',
    if (generated)
      toJson.length <= 80
          ? toJson
          : '  Map<String, dynamic> toJson() =>\n      _\$${className}ToJson(this);'
    else ...[
      '  Map<String, dynamic> toJson() => <String, dynamic>{',
      for (final f in fields)
        '    ${f.optional ? 'if (${f.name} != null) ' : ''}${dartString(f.key ?? f.name)}: '
            '${_jsonValue(f.name, f.declaredType)},',
      '  };',
    ],
    '}',
    '',
  ].join('\n');
}

/// 手写的 toJson 中类型为 [type] 的 [value]：嵌套的入参模型转成 Map，其他类型不变。
String _jsonValue(String value, String type) {
  if (type.endsWith('?')) {
    final result = _jsonValue(value, type.substring(0, type.length - 1));
    return result == value ? value : result.replaceFirst('$value.', '$value?.');
  }
  if (type.startsWith('List<')) {
    final item = _jsonValue('e', type.substring('List<'.length, type.length - 1));
    return item == 'e' ? value : '$value.map((e) => $item).toList()';
  }
  return RegExp(r'^ApiRequest\w+Model$').hasMatch(type) ? '$value.toJson()' : value;
}

/// 在统一导出文件（core/api/index.dart、core/models/index.dart）中按字母序添加 export。
void exportFromIndex(ChangeSet changes, String index, String uri) {
  if (!changes.exists(index)) {
    changes.create(index, "library;\n\nexport '$uri';\n");
    return;
  }
  final package = changes.project.packageUri(p.posix.join(p.posix.dirname(index), uri));
  changes.edit(
      index,
      (source) => parseDirectives(source).any((d) => d.keyword == 'export' && d.uri == package)
          ? source
          : addSortedExport(source, uri),
      manualStep: "export '$uri';");
}
