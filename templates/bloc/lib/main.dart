import 'package:flutter/widgets.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import 'app/app.dart';
import 'app/di.dart';
import 'core/storage/local_storage.dart';

/// 入口：初始化本地存储与依赖注入，runApp
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox<Object>(LocalStorage.boxName);
  configureDependencies();
  runApp(const App());
}
