import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/login_controller.dart';

class LoginView extends GetView<LoginController> {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.loginTitle.tr), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: controller.accountController,
            decoration: InputDecoration(labelText: LocaleKeys.loginAccount.tr),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller.passwordController,
            decoration: InputDecoration(labelText: LocaleKeys.loginPassword.tr),
            obscureText: true,
            onSubmitted: (_) => controller.submit(),
          ),
          const SizedBox(height: 32),
          Obx(
            () => FilledButton(
              onPressed: controller.submitting ? null : controller.submit,
              child: controller.submitting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(LocaleKeys.loginSubmit.tr),
            ),
          ),
        ],
      ),
    );
  }
}
