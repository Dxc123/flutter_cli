import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../l10n/locale_keys.dart';
import '../error/app_error.dart';

class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key, this.kind, this.onRetry});

  /// AppErrorKind 的名称（StateMixin 的 error 是字符串）
  final String? kind;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(parseAppErrorKind(kind).localeKey.tr),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: Text(LocaleKeys.commonRetry.tr)),
          ],
        ],
      ),
    );
  }
}
