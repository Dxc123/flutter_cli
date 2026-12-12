import 'package:flutter/material.dart';

import 'package:app_template/core/widgets/loading_view.dart';

/// 会话恢复期间显示，完成后由路由 redirect 跳转
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: LoadingView());
  }
}
