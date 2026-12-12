import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_template/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:app_template/features/auth/presentation/pages/login_page.dart';
import 'package:app_template/l10n/app_localizations.dart';
import 'package:app_template/l10n/app_localizations_en.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('登录页可以正常渲染', (tester) async {
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => AuthBloc(FakeAuthRepository()),
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizationsEn();
    expect(find.text(l10n.loginTitle), findsWidgets);
    expect(find.text(l10n.loginPhone), findsOneWidget);
  });
}
