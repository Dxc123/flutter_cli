import 'package:json_annotation/json_annotation.dart';

import '../user/user.dart';

part 'login_result.g.dart';

@JsonSerializable()
class LoginResult {
  const LoginResult({
    required this.token,
    required this.user,
    this.friends = const [],
  });

  @JsonKey(name: 'access_token', defaultValue: '')
  final String token;

  /// 嵌套对象：直接声明类型，自动调用 User.fromJson
  final User user;

  /// 嵌套列表
  @JsonKey(defaultValue: [])
  final List<User> friends;

  factory LoginResult.fromJson(Map<String, dynamic> json) =>
      _$LoginResultFromJson(json);

  Map<String, dynamic> toJson() => _$LoginResultToJson(this);
}
