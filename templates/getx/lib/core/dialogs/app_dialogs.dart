import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

import '../../l10n/locale_keys.dart';

/// 全局弹窗 / Loading / Toast，业务不直接调用 SmartDialog、Get.dialog、Get.snackbar。
abstract final class AppDialogs {
  static Future<void> toast(String message) => SmartDialog.showToast(message);

  static Future<void> toastError([String? message]) =>
      SmartDialog.showToast(message ?? LocaleKeys.errorUnknown.tr);

  static Future<void> showLoading() =>
      SmartDialog.showLoading(msg: LocaleKeys.commonLoading.tr);

  static Future<void> dismissLoading() =>
      SmartDialog.dismiss(status: SmartStatus.loading);

  /// 确认框，点击确定返回 true。
  static Future<bool> confirm(String content, {String? title}) async {
    final result = await SmartDialog.show<bool>(
      builder: (context) => AlertDialog(
        title: title == null ? null : Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => SmartDialog.dismiss(result: false),
            child: Text(LocaleKeys.commonCancel.tr),
          ),
          FilledButton(
            onPressed: () => SmartDialog.dismiss(result: true),
            child: Text(LocaleKeys.commonConfirm.tr),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
