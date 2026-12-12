import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/network/request_context.dart';
import 'package:app_template/features/auth/providers/auth_session_provider.dart';
import 'package:app_template/features/settings/providers/settings_provider.dart';

/// 实现 core 的 RequestContext：请求时读取当前会话和语言
class AppRequestContext implements RequestContext {
  AppRequestContext(this._ref);

  final Ref _ref;

  @override
  String? get token => _ref.read(authSessionProvider).valueOrNull?.token;

  @override
  String get languageTag => _ref.read(currentLocaleProvider).toLanguageTag();
}
