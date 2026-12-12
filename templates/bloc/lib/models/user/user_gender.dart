import 'package:json_annotation/json_annotation.dart';

/// 字段使用时必须配合 @JsonKey(unknownEnumValue: UserGender.unknown)，防止后端新增取值导致崩溃
enum UserGender {
  @JsonValue(0)
  unknown,
  @JsonValue(1)
  male,
  @JsonValue(2)
  female,
}
