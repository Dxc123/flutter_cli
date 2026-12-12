import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/app/services/auth_service.dart';

/// 已登录访问登录页 → 首页
class GuestMiddleware extends GetMiddleware {
  @override
  RouteSettings? redirect(String? route) {
    if (Get.find<AuthService>().isSignedIn) {
      return const RouteSettings(name: Routes.HOME);
    }
    return null;
  }
}
