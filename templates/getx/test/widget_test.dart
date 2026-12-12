import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:app_template/app/app.dart';
import 'package:app_template/app/services/settings_service.dart';
import 'package:app_template/core/config/app_config.dart';
import 'package:app_template/core/storage/settings_store.dart';
import 'package:app_template/core/storage/storage_keys.dart';
import 'package:app_template/l10n/langs/en_us.dart';
import 'package:app_template/l10n/locale_keys.dart';

import 'support/memory_settings_store.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    // 冒烟测试不走 bootstrap：不打开 GetStorage / 数据库，直接注册测试依赖
    Get.put<AppEnvironment>(const AppEnvironment(flavor: 'test', apiBaseUrl: ''));
    Get.put<SettingsStore>(MemorySettingsStore({StorageKeys.locale: 'en_US'}));
    Get.put(SettingsService(Get.find()));
  });

  tearDown(Get.reset); // 每个用例清空容器，防止互相污染

  testWidgets('未配置 API_BASE_URL 时启动页给出提示', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text(enUS[LocaleKeys.splashNotConfigured]!), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
