import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

final appLogger = Logger('App');

bool _initialized = false;

/// 初始化日志：debug 输出全部级别，release 只输出 INFO 及以上。
void initializeLogging() {
  if (_initialized) return;
  _initialized = true;
  Logger.root.level = kReleaseMode ? Level.INFO : Level.ALL;
  Logger.root.onRecord.listen((record) {
    developer.log(
      record.message,
      time: record.time,
      level: record.level.value,
      name: record.loggerName,
      error: record.error,
      stackTrace: record.stackTrace,
    );
  });
}
