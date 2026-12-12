import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:app_template/api/api_exception.dart';
import 'package:app_template/core/utils/extensions/context_extensions.dart';
import 'package:app_template/core/utils/toast_util.dart';
import '../bloc/auth_bloc.dart';
import '../widgets/login_form.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, current) => current.error != null && previous.error != current.error,
      listener: (context, state) => ToastUtil.show(state.error!.localizedMessage(context.l10n)),
      child: Scaffold(
        appBar: AppBar(title: Text(context.l10n.loginTitle), centerTitle: true),
        body: const LoginForm(),
      ),
    );
  }
}
