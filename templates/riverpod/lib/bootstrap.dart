import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// #db-begin
import 'package:isar_plus/isar_plus.dart';
// #db-end
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/app_request_context.dart';
// #db-begin
import 'app/database_schemas.dart';
import 'core/database/isar_provider.dart';
// #db-end
import 'core/logging/app_logger.dart';
import 'core/network/request_context.dart';
import 'core/storage/preferences_provider.dart';
import 'features/startup/pages/bootstrap_failure_app.dart';

/// 启动初始化：只能异步初始化的依赖在这里一次性注入
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeLogging();
  // #db-begin
  Isar? database;
  // #db-end
  try {
    final preferences = await SharedPreferences.getInstance();
    // #db-begin
    database = await openAppDatabase(appSchemas); // 不用数据库就删掉
    // #db-end
    runApp(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(PreferencesStore(preferences)),
          requestContextProvider.overrideWith(AppRequestContext.new),
          // #db-begin
          isarProvider.overrideWithValue(database),
          // #db-end
        ],
        child: const MyApp(),
      ),
    );
  } catch (error, stack) {
    // #db-begin
    database?.close();
    // #db-end
    appLogger.severe('Startup initialization failed', error, stack);
    runApp(const BootstrapFailureApp(onRetry: bootstrap)); // 启动失败兜底页，可重试
  }
}
