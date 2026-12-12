import 'dart:ui';

abstract final class AppLocales {
  static const fallback = Locale('en', 'US');

  static const supported = [
    Locale('en', 'US'),
    Locale('zh', 'CN'),
    Locale('zh', 'TW'),
    Locale('zh', 'HK'),
  ];

  /// 设置页可选的语言（zh_HK 与 zh_TW 共用文案，不单独列出）
  static const selectable = [Locale('en', 'US'), Locale('zh', 'CN'), Locale('zh', 'TW')];

  /// 系统语言映射：zh_Hant / zh_TW / zh_HK → zh_TW；其他 zh → zh_CN；不支持 → fallback
  static Locale resolve(Locale system) {
    if (system.languageCode == 'zh') {
      final traditional = system.scriptCode == 'Hant' ||
          system.countryCode == 'TW' ||
          system.countryCode == 'HK' ||
          system.countryCode == 'MO';
      return traditional ? const Locale('zh', 'TW') : const Locale('zh', 'CN');
    }
    return fallback;
  }

  /// 存储格式：languageCode_countryCode
  static String encode(Locale locale) =>
      [locale.languageCode, if (locale.countryCode != null) locale.countryCode].join('_');

  static Locale? decode(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split('_');
    return Locale(parts.first, parts.length > 1 ? parts[1] : null);
  }

  /// 语言名称用各自语言书写，不需要翻译
  static String displayName(Locale locale) => switch (encode(locale)) {
        'zh_CN' => '简体中文',
        'zh_TW' || 'zh_HK' => '繁體中文',
        _ => 'English',
      };
}
