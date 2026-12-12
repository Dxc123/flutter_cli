import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:app_template/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:app_template/features/auth/presentation/pages/login_page.dart';
import 'package:app_template/features/auth/presentation/pages/splash_page.dart';
import 'package:app_template/features/home/presentation/cubit/home_cubit.dart';
import 'package:app_template/features/home/presentation/pages/home_page.dart';
import 'package:app_template/features/main/presentation/pages/main_shell.dart';
import 'package:app_template/features/profile/presentation/pages/profile_page.dart';
import '../di.dart';
import 'go_router_refresh_stream.dart';
import 'routes.dart';

/// GoRouter 实例、路由表、redirect 登录拦截
class AppRouter {
  AppRouter(this._authBloc)
      : _refresh = GoRouterRefreshStream(_authBloc.stream.map((s) => s.status).distinct());

  final AuthBloc _authBloc;
  final GoRouterRefreshStream _refresh;

  late final GoRouter router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: _refresh,
    redirect: (context, state) {
      final status = _authBloc.state.status;
      final location = state.matchedLocation;
      if (status == AuthStatus.unknown) {
        return location == Routes.splash ? null : Routes.splash;
      }
      final atLogin = location == Routes.login;
      if (status == AuthStatus.unauthenticated) {
        return atLogin ? null : Routes.login;
      }
      if (atLogin || location == Routes.splash) return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (context, state) => const SplashPage()),
      GoRoute(path: Routes.login, builder: (context, state) => const LoginPage()),
      // 底部 Tab
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                // 页面级 Bloc 在 GoRoute 的 builder 中提供
                builder: (context, state) => BlocProvider(
                  create: (_) => HomeCubit(getIt())..load(),
                  child: const HomePage(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: Routes.profile, builder: (context, state) => const ProfilePage()),
            ],
          ),
        ],
      ),
    ],
  );

  void dispose() {
    router.dispose();
    _refresh.dispose();
  }
}
