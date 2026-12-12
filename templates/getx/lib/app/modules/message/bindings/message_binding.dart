import 'package:get/get.dart';

// #db-begin
import 'package:app_template/app/data/message/message_local_data_source.dart';
import 'package:app_template/core/database/database_service.dart';
// #db-end
import '../controllers/message_controller.dart';

class MessageBinding extends Bindings {
  @override
  void dependencies() {
    // #db-begin
    Get.lazyPut(() => MessageLocalDataSource(Get.find<DatabaseService>().isar));
    // #db-end
    Get.lazyPut<MessageController>(
      () => MessageController(
        auth: Get.find(),
        // #db-begin
        localDataSource: Get.find(),
        // #db-end
      ),
    );
  }
}
