import 'package:flutter_riverpod/flutter_riverpod.dart';

/// core 需要的业务数据（会话 token、当前语言）由 core 定义抽象，
/// 在 bootstrap 中 override，core 不 import features。
abstract interface class RequestContext {
  String? get token;

  String get languageTag;
}

final requestContextProvider = Provider<RequestContext>(
  (ref) => throw StateError('requestContextProvider must be overridden in bootstrap'),
);
