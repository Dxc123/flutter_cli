import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:app_template/l10n/locale_keys.dart';
import '../../me/views/me_view.dart';
import '../../message/views/message_view.dart';
import '../controllers/home_controller.dart';

/// Tab 容器可以 import 各 Tab 页的 view 和 binding
class HomeView extends GetView<HomeController> {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Obx(
        () => IndexedStack(
          index: controller.currentIndex,
          children: const [MessageView(), MeView()],
        ),
      ),
      bottomNavigationBar: Obx(
        () => NavigationBar(
          selectedIndex: controller.currentIndex,
          onDestinationSelected: controller.changeTab,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline),
              selectedIcon: const Icon(Icons.chat_bubble),
              label: LocaleKeys.homeTabMessage.tr,
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: LocaleKeys.homeTabMe.tr,
            ),
          ],
        ),
      ),
    );
  }
}
