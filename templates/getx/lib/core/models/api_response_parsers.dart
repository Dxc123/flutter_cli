/// 零散字段解析工具，DataSource 中解析 data 时使用
Map<String, dynamic> asJsonMap(Object? raw) =>
    raw is Map<String, dynamic> ? raw : const <String, dynamic>{};

List<T> parseList<T>(
  Object? raw,
  T Function(Map<String, dynamic> json) fromJson,
) {
  if (raw is! List) return const [];
  return raw.whereType<Map<String, dynamic>>().map(fromJson).toList();
}
