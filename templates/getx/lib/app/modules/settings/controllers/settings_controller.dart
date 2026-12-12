import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/app/services/settings_service.dart';

/// 语言、主题；状态在 SettingsService，页面 Controller 只转发动作
class SettingsController extends GetxController {
  SettingsController({required this.settings});

  final SettingsService settings;

  Locale get locale => settings.locale.value;

  ThemeMode get themeMode => settings.themeMode.value;

  Future<void> changeLocale(Locale value) => settings.changeLocale(value);

  Future<void> changeThemeMode(ThemeMode value) => settings.changeThemeMode(value);
}
