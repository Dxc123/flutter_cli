import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:app_template/app/data/auth/auth_remote_data_source.dart';
import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/app/services/auth_service.dart';
import 'package:app_template/core/dialogs/app_dialogs.dart';
import 'package:app_template/core/error/app_error.dart';
import 'package:app_template/l10n/locale_keys.dart';

class LoginController extends GetxController {
  LoginController({required this.dataSource, required this.auth, this.from});

  final AuthRemoteDataSource dataSource;
  final AuthService auth;

  /// 登录成功后返回的页面
  final String? from;

  final accountController = TextEditingController();
  final passwordController = TextEditingController();

  final _submitting = false.obs;

  bool get submitting => _submitting.value;

  Future<void> submit() async {
    final account = accountController.text.trim();
    final password = passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      AppDialogs.toast(LocaleKeys.loginInputRequired.tr);
      return;
    }
    if (_submitting.value) return;
    _submitting.value = true;
    try {
      final entity = await dataSource.login(account: account, password: password);
      await auth.signIn(entity);
      await Get.offAllNamed(from ?? Routes.HOME);
    } on AppError catch (error) {
      AppDialogs.toastError(error.kind.localeKey.tr);
    } finally {
      _submitting.value = false;
    }
  }

  @override
  void onClose() {
    accountController.dispose();
    passwordController.dispose();
    super.onClose();
  }
}
