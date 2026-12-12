import 'package:get/get.dart';

import 'package:app_template/app/data/auth/auth_remote_data_source.dart';
import '../controllers/login_controller.dart';

class LoginBinding extends Bindings {
  @override
  void dependencies() {
    // 路由参数在 Binding 中读取，传给 Controller 构造函数
    final arguments = Get.arguments;
    final from = arguments is Map ? arguments['from'] as String? : null;
    Get.lazyPut(() => AuthRemoteDataSource(Get.find()));
    Get.lazyPut<LoginController>(
      () => LoginController(dataSource: Get.find(), auth: Get.find(), from: from),
    );
  }
}
