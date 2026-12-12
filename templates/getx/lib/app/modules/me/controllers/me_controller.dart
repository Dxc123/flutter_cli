import 'package:get/get.dart';

import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/app/services/auth_service.dart';
import 'package:app_template/core/dialogs/app_dialogs.dart';
import 'package:app_template/core/models/auth_models.dart';
import 'package:app_template/l10n/locale_keys.dart';

class MeController extends GetxController {
  MeController({required this.auth});

  final AuthService auth;

  /// 在 Obx 内读取会订阅 session
  UserProfile? get user => auth.session.value?.user;

  void openSettings() => Get.toNamed(Routes.SETTINGS);

  Future<void> signOut() async {
    if (!await AppDialogs.confirm(LocaleKeys.meLogoutConfirm.tr)) return;
    await auth.signOut(); // AuthService 监听到会话为空后跳转登录页
  }
}
