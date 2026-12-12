/// 每个路由成对声明 name（kebab-case）和 path；跳转用 context.goNamed / pushNamed
abstract final class RouteNames {
  static const startup = 'startup';
  static const startupPath = '/startup';

  static const login = 'login';
  static const loginPath = '/login';

  static const home = 'home';
  static const homePath = '/home';

  static const me = 'me';
  static const mePath = '/me';

  static const settings = 'settings';
  static const settingsPath = '/settings';
}
