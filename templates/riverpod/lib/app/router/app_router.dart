import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:go_router/go_router.dart';

import 'package:app_template/core/config/app_config.dart';
import 'package:app_template/features/app_shell/pages/main_shell_page.dart';
import 'package:app_template/features/auth/pages/login_page.dart';
import 'package:app_template/features/auth/providers/auth_session_provider.dart';
import 'package:app_template/features/home/pages/home_page.dart';
import 'package:app_template/features/me/pages/me_page.dart';
import 'package:app_template/features/settings/pages/settings_page.dart';
import 'package:app_template/features/startup/pages/startup_page.dart';
import 'route_names.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // 会话变化时触发 redirect 重新计算
  final refresh = ValueNotifier<int>(0);
  ref.listen(authSessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: RouteNames.startupPath,
    refreshListenable: refresh,
    observers: [FlutterSmartDialog.observer],
    redirect: (context, state) {
      final location = state.matchedLocation;
      final atStartup = location == RouteNames.startupPath;
      final atLogin = location == RouteNames.loginPath;

      // 配置无效 → 启动页
      if (!ref.read(appEnvironmentProvider).isConfigured) {
        return atStartup ? null : RouteNames.startupPath;
      }
      // 会话恢复中 → 停留在启动页
      final session = ref.read(authSessionProvider);
      if (session.isLoading && !session.hasValue) {
        return atStartup ? null : RouteNames.startupPath;
      }
      final signedIn = session.valueOrNull != null;
      // 未登录 → 登录页，带上 from 以便登录后返回
      if (!signedIn) {
        if (atLogin) return null;
        final from = atStartup ? null : state.uri.toString();
        return Uri(
          path: RouteNames.loginPath,
          queryParameters: from == null ? null : {'from': from},
        ).toString();
      }
      // 已登录访问登录页 / 启动页 → 原页面或首页
      if (atLogin || atStartup) {
        return state.uri.queryParameters['from'] ?? RouteNames.homePath;
      }
      return null;
    },
    routes: [
      GoRoute(
        name: RouteNames.startup,
        path: RouteNames.startupPath,
        builder: (context, state) => const StartupPage(),
      ),
      GoRoute(
        name: RouteNames.login,
        path: RouteNames.loginPath,
        builder: (context, state) => const LoginPage(),
      ),
      // 底部 Tab：每个 Tab 保留自己的导航栈
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShellPage(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: RouteNames.home,
                path: RouteNames.homePath,
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                name: RouteNames.me,
                path: RouteNames.mePath,
                builder: (context, state) => const MePage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        name: RouteNames.settings,
        path: RouteNames.settingsPath,
        builder: (context, state) => const SettingsPage(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
