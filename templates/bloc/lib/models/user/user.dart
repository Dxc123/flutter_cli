import 'package:json_annotation/json_annotation.dart';

import '../converters/int_bool_converter.dart';
import '../converters/string_converter.dart';
import '../converters/timestamp_converter.dart';
import 'user_gender.dart';

part 'user.g.dart';

@JsonSerializable()
class User {
  const User({
    required this.id,
    required this.nickName,
    this.avatar,
    this.age = 0,
    this.isVip = false,
    this.gender = UserGender.unknown,
    this.tags = const [],
    this.createdAt,
    this.isSelected = false,
  });

  /// 后端可能返回 int 或 String，统一转为 String
  @StringConverter()
  final String id;

  /// 字段名映射
  @JsonKey(name: 'nick_name', defaultValue: '')
  final String nickName;

  /// 可空字段
  @JsonKey(name: 'avatar_url')
  final String? avatar;

  /// 默认值兜底
  @JsonKey(defaultValue: 0)
  final int age;

  /// 0/1 → bool
  @JsonKey(name: 'is_vip')
  @IntBoolConverter()
  final bool isVip;

  /// 枚举 + 未知值兜底
  @JsonKey(defaultValue: UserGender.unknown, unknownEnumValue: UserGender.unknown)
  final UserGender gender;

  /// 列表默认空数组
  @JsonKey(defaultValue: [])
  final List<String> tags;

  /// 时间戳 → DateTime
  @JsonKey(name: 'created_at')
  @TimestampConverter()
  final DateTime? createdAt;

  /// 仅本地 UI 状态，不参与序列化
  @JsonKey(includeFromJson: false, includeToJson: false)
  final bool isSelected;

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);

  Map<String, dynamic> toJson() => _$UserToJson(this);
}
