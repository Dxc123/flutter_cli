import 'package:flutter/material.dart';

/// ThemeData、颜色、字体
abstract final class AppTheme {
  static const _seed = Colors.blue;

  static final light = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _seed),
    useMaterial3: true,
  );

  static final dark = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark),
    useMaterial3: true,
  );
}
