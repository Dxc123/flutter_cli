import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// 按接口路径返回固定的协议 JSON，并记录请求，连同解析一起测到：
/// `dioProvider.overrideWithValue(Dio()..httpClientAdapter = adapter)`
class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.responses);

  /// 接口路径 → 根据入参返回响应 JSON（含 code / msg / data）
  final Map<String, Object? Function(Map<String, dynamic> body)> responses;

  /// 收到的入参，按请求顺序
  final requests = <Map<String, dynamic>>[];

  /// 为 true 时模拟网络断开
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = options.data as Map<String, dynamic>? ?? const {};
    requests.add(body);
    if (offline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    final response = responses[options.path];
    if (response == null) throw StateError('没有配置接口 ${options.path} 的响应');
    return ResponseBody.fromString(
      jsonEncode(response(body)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
