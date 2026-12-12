/// 统一响应信封：{ "code": 0, "msg": "success", "data": ... }
class ApiResponse<T> {
  const ApiResponse({required this.code, required this.message, this.data});

  factory ApiResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? raw) parser,
  ) {
    final raw = json['data'];
    return ApiResponse(
      code: (json['code'] as num?)?.toInt() ?? -1,
      message: json['msg'] as String? ?? '',
      data: raw == null ? null : parser(raw),
    );
  }

  final int code;
  final String message;
  final T? data;

  bool get isSuccess => code == 0;
}
