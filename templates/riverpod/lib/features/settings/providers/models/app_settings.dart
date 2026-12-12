import 'package:flutter/material.dart';

/// 设置状态：不可变，配 copyWith
class AppSettings {
  const AppSettings({this.locale, this.themeMode = ThemeMode.system});

  /// null 表示跟随系统
  final Locale? locale;
  final ThemeMode themeMode;

  AppSettings copyWith({Locale? Function()? locale, ThemeMode? themeMode}) => AppSettings(
        locale: locale == null ? this.locale : locale(),
        themeMode: themeMode ?? this.themeMode,
      );
}
