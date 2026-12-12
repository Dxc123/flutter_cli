import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:app_template/app/router/route_names.dart';
import 'package:app_template/core/dialogs/app_dialogs.dart';
import 'package:app_template/features/auth/providers/auth_session_provider.dart';
import 'package:app_template/l10n/app_localizations.dart';

class MePage extends ConsumerWidget {
  const MePage({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final message = AppLocalizations.of(context).meLogoutConfirm;
    if (!await AppDialogs.confirm(message)) return;
    // 会话清空后由路由守卫跳转登录页
    await ref.read(authSessionProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(authSessionProvider.select((s) => s.valueOrNull?.user));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.meTitle), centerTitle: true),
      body: ListView(
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(user?.nickName ?? ''),
            subtitle: Text(user?.id ?? ''),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(l10n.meSettings),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.pushNamed(RouteNames.settings),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l10n.meLogout),
            onTap: () => _signOut(context, ref),
          ),
        ],
      ),
    );
  }
}
