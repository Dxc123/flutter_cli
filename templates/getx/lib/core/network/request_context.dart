/// core 需要的业务数据（会话 token、当前语言）由 core 定义抽象，
/// 在 app/bindings/app_request_context.dart 实现并注册，core 不 Get.find 上层类型。
abstract interface class RequestContext {
  String? get token;

  String get languageTag;
}
