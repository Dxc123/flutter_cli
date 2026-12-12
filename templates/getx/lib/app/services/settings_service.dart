import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/core/storage/settings_store.dart';
import 'package:app_template/core/storage/storage_keys.dart';
import 'package:app_template/l10n/app_locales.dart';

/// 语言、主题：调用 Get.updateLocale / Get.changeThemeMode 并持久化
class SettingsService extends GetxService {
  SettingsService(this._store);

  final SettingsStore _store;

  late final Rx<Locale> locale = _readLocale().obs;
  late final Rx<ThemeMode> themeMode = _readThemeMode().obs;

  /// 请求头里的语言
  String get languageTag => locale.value.toLanguageTag();

  Future<void> changeLocale(Locale value) async {
    locale.value = value;
    await Get.updateLocale(value);
    await _store.write(StorageKeys.locale, AppLocales.encode(value));
  }

  Future<void> changeThemeMode(ThemeMode value) async {
    themeMode.value = value;
    Get.changeThemeMode(value);
    await _store.write(StorageKeys.themeMode, value.name);
  }

  Locale _readLocale() =>
      AppLocales.decode(_store.read<String>(StorageKeys.locale)) ??
      AppLocales.resolve(Get.deviceLocale ?? AppLocales.fallback);

  ThemeMode _readThemeMode() =>
      ThemeMode.values.asNameMap()[_store.read<String>(StorageKeys.themeMode)] ??
      ThemeMode.system;
}
