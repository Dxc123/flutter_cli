import 'package:json_annotation/json_annotation.dart';

/// 任意类型 → String
class StringConverter implements JsonConverter<String, Object?> {
  const StringConverter();

  @override
  String fromJson(Object? json) => json?.toString() ?? '';

  @override
  String toJson(String object) => object;
}
