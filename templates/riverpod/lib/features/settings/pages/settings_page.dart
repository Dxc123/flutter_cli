import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/l10n/app_localizations.dart';
import '../providers/settings_provider.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final themeLabels = {
      ThemeMode.system: l10n.settingsThemeSystem,
      ThemeMode.light: l10n.settingsThemeLight,
      ThemeMode.dark: l10n.settingsThemeDark,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle), centerTitle: true),
      body: ListView(
        children: [
          _SectionTitle(l10n.settingsLanguage),
          for (final locale in <Locale?>[null, ...appLocales])
            ListTile(
              title: Text(locale == null ? l10n.settingsLanguageSystem : localeDisplayName(locale)),
              trailing: settings.locale == locale ? const Icon(Icons.check) : null,
              onTap: () => notifier.changeLocale(locale),
            ),
          _SectionTitle(l10n.settingsTheme),
          for (final MapEntry(key: mode, value: label) in themeLabels.entries)
            ListTile(
              title: Text(label),
              trailing: settings.themeMode == mode ? const Icon(Icons.check) : null,
              onTap: () => notifier.changeThemeMode(mode),
            ),
        ],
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
