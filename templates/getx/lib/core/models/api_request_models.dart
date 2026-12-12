import 'package:json_annotation/json_annotation.dart';

part 'api_request_models.g.dart';

/// 入参模型：ApiRequest + 字段名按字母排序拼接 + Model，同样字段组合的接口共用
@JsonSerializable(createFactory: false)
class ApiRequestAccountPasswordModel {
  const ApiRequestAccountPasswordModel({
    required this.account,
    required this.password,
  });

  final String account;
  final String password;

  Map<String, dynamic> toJson() => _$ApiRequestAccountPasswordModelToJson(this);
}

@JsonSerializable(createFactory: false)
class ApiRequestPagePageSizeModel {
  const ApiRequestPagePageSizeModel({required this.page, required this.pageSize});

  final int page;
  @JsonKey(name: 'page_size')
  final int pageSize;

  Map<String, dynamic> toJson() => _$ApiRequestPagePageSizeModelToJson(this);
}
