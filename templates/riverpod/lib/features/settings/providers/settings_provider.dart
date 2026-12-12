import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/storage/preferences_provider.dart';
import 'package:app_template/core/storage/storage_keys.dart';
import 'models/app_settings.dart';

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// 当前生效的语言（跟随系统时按 resolveAppLocale 回退），用于请求头等非 UI 场景
final currentLocaleProvider = Provider<Locale>((ref) {
  final locale = ref.watch(settingsProvider.select((s) => s.locale));
  return locale ?? resolveAppLocale(PlatformDispatcher.instance.locale);
});

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final store = ref.watch(preferencesProvider);
    return AppSettings(
      locale: _decodeLocale(store.read<String>(StorageKeys.locale)),
      themeMode: ThemeMode.values.asNameMap()[store.read<String>(StorageKeys.themeMode)] ??
          ThemeMode.system,
    );
  }

  /// 传 null 表示跟随系统
  Future<void> changeLocale(Locale? locale) async {
    state = state.copyWith(locale: () => locale);
    final store = ref.read(preferencesProvider);
    if (locale == null) {
      await store.remove(StorageKeys.locale);
    } else {
      await store.write(StorageKeys.locale, locale.toLanguageTag());
    }
  }

  Future<void> changeThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await ref.read(preferencesProvider).write(StorageKeys.themeMode, mode.name);
  }

  static Locale? _decodeLocale(String? tag) {
    if (tag == null || tag.isEmpty) return null;
    final parts = tag.split('-');
    return parts.length > 1 && parts[1] == 'Hant'
        ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
        : Locale(parts.first);
  }
}

/// 应用支持的语言（与 lib/l10n 下的 ARB 对应）
const appLocales = [
  Locale('en'),
  Locale('zh'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
];

/// 语言回退：zh_Hant / zh_TW / zh_HK → 繁体；其他 zh → 简体；不支持 → en
Locale resolveAppLocale(Locale? system) {
  if (system == null) return appLocales.first;
  if (system.languageCode == 'zh') {
    final traditional = system.scriptCode == 'Hant' ||
        const {'TW', 'HK', 'MO'}.contains(system.countryCode);
    return traditional ? appLocales[2] : appLocales[1];
  }
  return appLocales.first;
}

/// 语言名称用各自语言书写，不需要翻译
String localeDisplayName(Locale locale) => switch (locale) {
      Locale(languageCode: 'zh', scriptCode: 'Hant') => '繁體中文',
      Locale(languageCode: 'zh') => '简体中文',
      _ => 'English',
    };
