import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/locale_keys.dart';
import '../controllers/me_controller.dart';

class MeView extends GetView<MeController> {
  const MeView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(LocaleKeys.meTitle.tr), centerTitle: true),
      body: ListView(
        children: [
          Obx(() {
            final user = controller.user;
            return ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(user?.nickName ?? ''),
              subtitle: Text(user?.id ?? ''),
            );
          }),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(LocaleKeys.meSettings.tr),
            trailing: const Icon(Icons.chevron_right),
            onTap: controller.openSettings,
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(LocaleKeys.meLogout.tr),
            onTap: controller.signOut,
          ),
        ],
      ),
    );
  }
}
