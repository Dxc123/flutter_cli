// ignore_for_file: constant_identifier_names
part of 'app_pages.dart';

/// 对外使用的完整路径：跳转只用 Routes.XXX
abstract class Routes {
  Routes._();

  static const SPLASH = _Paths.SPLASH;
  static const LOGIN = _Paths.LOGIN;
  static const HOME = _Paths.HOME;
  static const SETTINGS = _Paths.SETTINGS;
  static const NOT_FOUND = _Paths.NOT_FOUND;
}

/// 路径片段，只在 routes 目录内使用
abstract class _Paths {
  _Paths._();

  static const SPLASH = '/splash';
  static const LOGIN = '/login';
  static const HOME = '/home';
  static const SETTINGS = '/settings';
  static const NOT_FOUND = '/not-found';
}
