import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/not_found_controller.dart';

class NotFoundView extends GetView<NotFoundController> {
  const NotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.notFoundTitle.tr)),
      body: Center(
        child: TextButton(
          onPressed: controller.backHome,
          child: Text(LocaleKeys.notFoundBackHome.tr),
        ),
      ),
    );
  }
}
