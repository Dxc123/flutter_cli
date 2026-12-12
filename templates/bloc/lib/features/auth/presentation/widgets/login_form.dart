import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:app_template/core/utils/extensions/context_extensions.dart';
import 'package:app_template/core/utils/toast_util.dart';
import 'package:app_template/core/widgets/app_button.dart';
import '../bloc/auth_bloc.dart';

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    if (phone.isEmpty || password.isEmpty) {
      ToastUtil.show(context.l10n.loginInputRequired);
      return;
    }
    context.read<AuthBloc>().add(AuthLoginRequested(phone: phone, password: password));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          controller: _phoneController,
          decoration: InputDecoration(labelText: l10n.loginPhone),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _passwordController,
          decoration: InputDecoration(labelText: l10n.loginPassword),
          obscureText: true,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 32),
        BlocSelector<AuthBloc, AuthState, bool>(
          selector: (state) => state.submitting,
          builder: (context, submitting) => AppButton(
            text: l10n.loginSubmit,
            loading: submitting,
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}
