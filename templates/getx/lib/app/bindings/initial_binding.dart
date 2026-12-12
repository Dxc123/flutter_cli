import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';

import 'package:app_template/core/network/api_client.dart';
import 'package:app_template/core/network/dio_factory.dart';
import 'package:app_template/core/network/request_context.dart';
import 'package:app_template/core/storage/secure_store.dart';
import 'package:app_template/app/services/auth_service.dart';
import 'app_request_context.dart';

/// 全局依赖：会话、Dio、ApiClient、SDK Service
class InitialBinding extends Bindings {
  @override
  void dependencies() {
    Get.put(SecureStore(const FlutterSecureStorage()), permanent: true); // 会话凭证
    Get.put(AuthService(Get.find<SecureStore>()), permanent: true);
    Get.put<RequestContext>(AppRequestContext(Get.find(), Get.find()), permanent: true);
    Get.put<Dio>(createDio(Get.find(), Get.find()), permanent: true);
    Get.put(ApiClient(Get.find()), permanent: true);
  }
}
