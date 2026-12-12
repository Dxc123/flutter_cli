import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:app_template/core/config/app_config.dart';
import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/app/services/auth_service.dart';

/// 配置无效 → 启动页；未登录 → 登录页
class AuthMiddleware extends GetMiddleware {
  @override
  RouteSettings? redirect(String? route) {
    if (!Get.find<AppEnvironment>().isConfigured) {
      return const RouteSettings(name: Routes.SPLASH);
    }
    if (!Get.find<AuthService>().isSignedIn) {
      return RouteSettings(name: Routes.LOGIN, arguments: {'from': route});
    }
    return null;
  }
}
