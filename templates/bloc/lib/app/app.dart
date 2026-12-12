import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:app_template/core/theme/app_theme.dart';
import 'package:app_template/core/utils/toast_util.dart';
import 'package:app_template/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:app_template/l10n/app_localizations.dart';
import 'di.dart';
import 'router/app_router.dart';

/// MaterialApp.router + 全局 BlocProvider
class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final AuthBloc _authBloc = getIt<AuthBloc>();
  late final AppRouter _appRouter = AppRouter(_authBloc);

  @override
  void dispose() {
    _appRouter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [BlocProvider<AuthBloc>.value(value: _authBloc)],
      child: MaterialApp.router(
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        debugShowCheckedModeBanner: false,
        routerConfig: _appRouter.router,
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    );
  }
}
