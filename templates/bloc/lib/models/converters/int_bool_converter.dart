import 'package:json_annotation/json_annotation.dart';

/// 0/1 ↔ bool
class IntBoolConverter implements JsonConverter<bool, Object?> {
  const IntBoolConverter();

  @override
  bool fromJson(Object? json) => json == 1 || json == true || json == '1';

  @override
  int toJson(bool object) => object ? 1 : 0;
}
