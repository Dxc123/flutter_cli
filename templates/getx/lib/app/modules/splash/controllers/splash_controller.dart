import 'package:get/get.dart';

import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/app/services/auth_service.dart';
import 'package:app_template/core/config/app_config.dart';

/// 启动页：配置校验、会话恢复，完成后 Get.offAllNamed
class SplashController extends GetxController {
  SplashController({required this.environment, required this.auth});

  final AppEnvironment environment;
  final AuthService auth;

  final _notConfigured = false.obs;

  bool get notConfigured => _notConfigured.value;

  @override
  void onReady() {
    super.onReady();
    _start();
  }

  Future<void> _start() async {
    if (!environment.isConfigured) {
      _notConfigured.value = true;
      return;
    }
    await auth.restore();
    await Get.offAllNamed(auth.isSignedIn ? Routes.HOME : Routes.LOGIN);
  }
}
