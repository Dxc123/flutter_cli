import 'package:json_annotation/json_annotation.dart';

part 'base_response.g.dart';

/// 统一响应，后端约定格式：{ "code": 0, "msg": "success", "data": {...} }
@JsonSerializable(genericArgumentFactories: true)
class BaseResponse<T> {
  const BaseResponse({required this.code, required this.message, this.data});

  @JsonKey(defaultValue: -1)
  final int code;

  @JsonKey(name: 'msg', defaultValue: '')
  final String message;

  final T? data;

  bool get isSuccess => code == 0;

  factory BaseResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json) fromJsonT,
  ) =>
      _$BaseResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value) toJsonT) =>
      _$BaseResponseToJson(this, toJsonT);
}
