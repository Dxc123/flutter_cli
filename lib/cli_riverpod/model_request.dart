/// JSON 示例 → 入参模型，写法见 request_models.dart。
library;

import '../cli_codegen/change_set.dart';
import '../cli_codegen/flutter_project.dart';
import '../cli_codegen/json_model.dart';
import '../cli_codegen/json_source.dart';
import 'model_render.dart';
import 'model_source.dart';
import 'request_models.dart';

/// 在 [changes] 中准备好 [json] 及其嵌套对象的入参模型，返回类名，第一个是 [json] 对应的。
///
/// 字段保持示例的类型，不转换 id 和时间；部分示例缺少或为 null 的字段可以不传。
List<String> addRequestModels(ChangeSet changes, Object? json) {
  final samples = <String, Set<JsonObject>>{};
  final fields = <String, List<InferredField>>{};

  // 类名由字段决定，因此合并同一请求中字段组合相同的对象再推断类型，如坐标有的是 1、有的是 1.5
  String visit(List<JsonObject> objects) {
    final className = _className(objects);
    final all = samples[className] ??= Set.identity();
    if (all.containsAll(objects)) return className;
    all.addAll(objects);
    if (_className(all) != className) {
      throw CliException('有的对象键名只是写法不同（如 page_size 和 pageSize），'
          '都会生成 $className。请先在 JSON 中统一键名');
    }
    int count;
    do {
      count = all.length; // 处理嵌套对象时可能又遇到同一个类
      fields[className] = inferFields(all.toList(),
          conversions: const {}, nested: (_, objects, {required inList}) => visit(objects));
    } while (all.length != count);
    return className;
  }

  final (objects, _) = unwrapSamples(json, isRequest: true);
  final used = <String>{};
  void collect(String className) {
    if (!used.add(className)) return;
    for (final InferredField(:type) in fields[className]!) {
      if (type.isModel) collect(type.base);
    }
  }

  collect(visit(objects));
  for (final className in used) {
    final request = [
      for (final InferredField(:key, :name, :type, :optional) in fields[className]!)
        RequestField(name, type.name, key: key, optional: optional),
    ];
    _checkKeys(changes, className, request);
    ensureRequestModel(changes, request);
  }
  return used.toList();
}

/// 已有的同名类对应的键名不同时抛出 [CliException]，否则会用错误的键名发送。
void _checkKeys(ChangeSet changes, String className, List<RequestField> fields) {
  final cls = sourceClasses(changes.read(requestModelsPath) ?? '')
      .where((cls) => cls.name == className && cls.header.contains('@JsonSerializable'))
      .firstOrNull;
  if (cls == null) return;
  final renamed = usesFieldRename(changes.project);
  final keys = {
    for (final field in declaredFields(cls)) field.name: field.key ?? (renamed ? null : field.name),
  };
  for (final RequestField(:name, :key) in fields) {
    if (keys[name] case final existing? when existing != key) {
      throw CliException('$requestModelsPath 中已有 $className，但 $name 的键名是 $existing，'
          '与示例中的 $key 不同。类名由字段组合决定，请先统一键名');
    }
  }
}

String _className(Iterable<JsonObject> objects) {
  final used = <String>{};
  return requestClassName([
    for (final key in {for (final object in objects) ...object.keys}) modelFieldName(key, used),
  ]);
}
