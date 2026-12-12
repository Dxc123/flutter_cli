import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/app_locales.dart';
import 'package:app_template/l10n/app_translations.dart';
import 'package:app_template/l10n/locale_keys.dart';

/// 启动失败兜底页（不走路由，不建模块）
class BootstrapFailureApp extends StatelessWidget {
  const BootstrapFailureApp({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      translations: AppTranslations(),
      locale: AppLocales.resolve(Get.deviceLocale ?? AppLocales.fallback),
      fallbackLocale: AppLocales.fallback,
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 12),
              Text(LocaleKeys.bootstrapFailed.tr),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: Text(LocaleKeys.commonRetry.tr)),
            ],
          ),
        ),
      ),
    );
  }
}
