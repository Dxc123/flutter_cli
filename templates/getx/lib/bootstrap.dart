import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'app/app.dart';
import 'app/bootstrap_failure_app.dart';
// #db-begin
import 'app/data/database_schemas.dart';
// #db-end
import 'app/services/settings_service.dart';
import 'core/config/app_config.dart';
// #db-begin
import 'core/constants/app_constants.dart';
import 'core/database/database_service.dart';
// #db-end
import 'core/logging/app_logger.dart';
import 'core/storage/get_storage_store.dart';
import 'core/storage/settings_store.dart';

/// 启动初始化：首帧前必须就绪、或 MyApp.build 里要用的依赖在这里一次性注册
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeLogging();
  try {
    Get.put<AppEnvironment>(AppEnvironment.fromDefines(), permanent: true);
    await Get.putAsync<SettingsStore>(GetStorageStore.create, permanent: true);
    // #db-begin
    await Get.putAsync<DatabaseService>(
      () => DatabaseService.open(appSchemas, name: AppConstants.databaseName),
      permanent: true,
    );
    // #db-end
    Get.put(SettingsService(Get.find()), permanent: true); // MyApp 需要 locale / themeMode
    runApp(const MyApp());
  } catch (error, stack) {
    appLogger.severe('Startup initialization failed', error, stack);
    await Get.deleteAll(force: true); // DatabaseService.onClose 中关闭数据库
    runApp(const BootstrapFailureApp(onRetry: bootstrap)); // 启动失败兜底页，可重试
  }
}
