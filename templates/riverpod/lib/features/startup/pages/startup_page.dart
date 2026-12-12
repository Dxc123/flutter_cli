import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/config/app_config.dart';
import 'package:app_template/core/widgets/app_loading_view.dart';
import 'package:app_template/l10n/app_localizations.dart';

/// 启动页：配置校验；会话恢复完成后由路由守卫跳转
class StartupPage extends ConsumerWidget {
  const StartupPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configured = ref.watch(appEnvironmentProvider).isConfigured;
    return Scaffold(
      body: configured
          ? const AppLoadingView()
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  AppLocalizations.of(context).startupNotConfigured,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
    );
  }
}
