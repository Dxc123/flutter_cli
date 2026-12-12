import 'package:app_template/core/network/request_context.dart';
import 'package:app_template/app/services/auth_service.dart';
import 'package:app_template/app/services/settings_service.dart';

/// 实现 core 的 RequestContext，桥接 AuthService / SettingsService
class AppRequestContext implements RequestContext {
  AppRequestContext(this._auth, this._settings);

  final AuthService _auth;
  final SettingsService _settings;

  @override
  String? get token => _auth.session.value?.token;

  @override
  String get languageTag => _settings.languageTag;
}
