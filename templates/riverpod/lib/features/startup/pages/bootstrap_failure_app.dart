import 'package:flutter/material.dart';

import 'package:app_template/l10n/app_localizations.dart';

/// 启动失败兜底页：不依赖 ProviderScope 和路由
class BootstrapFailureApp extends StatelessWidget {
  const BootstrapFailureApp({super.key, required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48),
                  const SizedBox(height: 12),
                  Text(l10n.bootstrapFailed),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
