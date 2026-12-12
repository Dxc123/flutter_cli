import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/core/widgets/app_loading_view.dart';
import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/splash_controller.dart';

class SplashView extends GetView<SplashController> {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Obx(
        () => controller.notConfigured
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    LocaleKeys.splashNotConfigured.tr,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : const AppLoadingView(),
      ),
    );
  }
}
