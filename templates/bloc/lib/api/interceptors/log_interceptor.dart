import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 请求日志（只在 debug 模式注册）
class AppLogInterceptor extends LogInterceptor {
  AppLogInterceptor()
      : super(
          requestBody: true,
          responseBody: true,
          logPrint: (object) => debugPrint(object.toString()),
        );
}
