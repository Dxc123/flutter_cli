import 'package:json_annotation/json_annotation.dart';

part 'page_data.g.dart';

/// 分页结构，后端约定格式：{ "list": [...], "total": 100, "page": 1, "page_size": 20 }
@JsonSerializable(genericArgumentFactories: true)
class PageData<T> {
  const PageData({
    this.list = const [],
    this.total = 0,
    this.page = 1,
    this.pageSize = 20,
  });

  @JsonKey(defaultValue: [])
  final List<T> list;

  @JsonKey(defaultValue: 0)
  final int total;

  @JsonKey(defaultValue: 1)
  final int page;

  @JsonKey(name: 'page_size', defaultValue: 20)
  final int pageSize;

  bool get hasMore => page * pageSize < total;

  factory PageData.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json) fromJsonT,
  ) =>
      _$PageDataFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value) toJsonT) =>
      _$PageDataToJson(this, toJsonT);
}
