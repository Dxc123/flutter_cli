import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

import 'package:app_template/l10n/app_localizations.dart';

/// 全局弹窗 / Loading / Toast，业务不直接调用 SmartDialog。
abstract final class AppDialogs {
  static Future<void> toast(String message) => SmartDialog.showToast(message);

  static Future<void> showLoading() => SmartDialog.showLoading<void>();

  static Future<void> dismissLoading() =>
      SmartDialog.dismiss(status: SmartStatus.loading);

  /// 确认框，点击确定返回 true。
  static Future<bool> confirm(String content, {String? title}) async {
    final result = await SmartDialog.show<bool>(
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return AlertDialog(
          title: title == null ? null : Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => SmartDialog.dismiss(result: false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => SmartDialog.dismiss(result: true),
              child: Text(l10n.commonConfirm),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }
}
