import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/dialogs/app_dialogs.dart';
import 'package:app_template/core/error/app_error.dart';
import 'package:app_template/l10n/app_localizations.dart';
import '../providers/login_provider.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final account = _accountController.text.trim();
    final password = _passwordController.text;
    if (account.isEmpty || password.isEmpty) {
      AppDialogs.toast(l10n.loginInputRequired);
      return;
    }
    final error = await ref
        .read(loginProvider.notifier)
        .submit(account: account, password: password);
    if (error != null) AppDialogs.toast(error.message(l10n));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final submitting = ref.watch(loginProvider.select((s) => s.submitting));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.loginTitle), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _accountController,
            decoration: InputDecoration(labelText: l10n.loginAccount),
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
          FilledButton(
            onPressed: submitting ? null : _submit,
            child: submitting
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.loginSubmit),
          ),
        ],
      ),
    );
  }
}
