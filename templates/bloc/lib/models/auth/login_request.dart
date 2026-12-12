import 'package:json_annotation/json_annotation.dart';

part 'login_request.g.dart';

/// 请求模型：只需 toJson
@JsonSerializable(createFactory: false)
class LoginRequest {
  const LoginRequest({required this.phone, required this.password});

  final String phone;

  @JsonKey(name: 'pwd')
  final String password;

  Map<String, dynamic> toJson() => _$LoginRequestToJson(this);
}
