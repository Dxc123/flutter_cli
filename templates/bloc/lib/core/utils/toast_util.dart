import 'package:flutter/material.dart';

/// 挂在 MaterialApp.router 的 scaffoldMessengerKey 上，不依赖 BuildContext 弹提示
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

abstract final class ToastUtil {
  static void show(String message) {
    scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }
}
