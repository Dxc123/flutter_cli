import 'package:json_annotation/json_annotation.dart';

part 'api_auth_entity.g.dart';

/// 接口实体：结构与协议一一对应，字段全部可空
@JsonSerializable()
class ApiLoginEntity {
  const ApiLoginEntity({this.token, this.user});

  factory ApiLoginEntity.fromJson(Map<String, dynamic> json) =>
      _$ApiLoginEntityFromJson(json);

  @JsonKey(name: 'access_token')
  final String? token;
  final ApiUserEntity? user;

  Map<String, dynamic> toJson() => _$ApiLoginEntityToJson(this);
}

@JsonSerializable()
class ApiUserEntity {
  const ApiUserEntity({this.id, this.nickName, this.avatar});

  factory ApiUserEntity.fromJson(Map<String, dynamic> json) =>
      _$ApiUserEntityFromJson(json);

  @JsonKey(fromJson: _idFromJson)
  final String? id;
  @JsonKey(name: 'nick_name')
  final String? nickName;
  @JsonKey(name: 'avatar_url')
  final String? avatar;

  Map<String, dynamic> toJson() => _$ApiUserEntityToJson(this);

  /// 后端可能返回 int 或 String
  static String? _idFromJson(Object? value) => value?.toString();
}
