import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/app_locales.dart';
import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/settings_controller.dart';

class SettingsView extends GetView<SettingsController> {
  const SettingsView({super.key});

  static const _themeLabels = {
    ThemeMode.system: LocaleKeys.settingsThemeSystem,
    ThemeMode.light: LocaleKeys.settingsThemeLight,
    ThemeMode.dark: LocaleKeys.settingsThemeDark,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.settingsTitle.tr), centerTitle: true),
      body: Obx(
        () => ListView(
          children: [
            _SectionTitle(LocaleKeys.settingsLanguage.tr),
            for (final locale in AppLocales.selectable)
              ListTile(
                title: Text(AppLocales.displayName(locale)),
                trailing: AppLocales.encode(locale) == AppLocales.encode(controller.locale)
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => controller.changeLocale(locale),
              ),
            _SectionTitle(LocaleKeys.settingsTheme.tr),
            for (final MapEntry(key: mode, value: label) in _themeLabels.entries)
              ListTile(
                title: Text(label.tr),
                trailing: mode == controller.themeMode ? const Icon(Icons.check) : null,
                onTap: () => controller.changeThemeMode(mode),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }
}
