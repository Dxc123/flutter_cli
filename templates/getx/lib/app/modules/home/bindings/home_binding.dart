import 'package:get/get.dart';

import '../../me/bindings/me_binding.dart';
import '../../message/bindings/message_binding.dart';
import '../controllers/home_controller.dart';

class HomeBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => HomeController());
    // Tab 页 Controller 跟随 HOME 路由的生命周期
    MessageBinding().dependencies();
    MeBinding().dependencies();
  }
}
