import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

import 'package:app_template/models/models.dart';

/// 本地存储封装：普通设置放 Hive Box，会话凭证（token、用户信息）放 secure storage。
/// main.dart 中 runApp 前需完成 Hive.initFlutter() 并打开 [boxName]。
class LocalStorage {
  LocalStorage(this._box, this._secure);

  /// 发布后不能改名
  static const boxName = 'settings';

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';
  static const _themeModeKey = 'theme_mode';

  final Box<Object> _box;
  final FlutterSecureStorage _secure;

  String? _token;
  User? _user;

  /// 内存中的 token，拦截器同步读取
  String? get token => _token;

  User? get user => _user;

  /// 启动时从 secure storage 读取会话
  Future<void> loadSession() async {
    try {
      _token = await _secure.read(key: _tokenKey);
      final raw = await _secure.read(key: _userKey);
      _user = raw == null ? null : User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error) {
      debugPrint('loadSession failed: $error');
      _token = null;
      _user = null;
    }
    if (_token == null || _token!.isEmpty || _user == null) {
      _token = null;
      _user = null;
    }
  }

  Future<void> saveSession({required String token, required User user}) async {
    await _secure.write(key: _tokenKey, value: token);
    await _secure.write(key: _userKey, value: jsonEncode(user.toJson()));
    _token = token;
    _user = user;
  }

  Future<void> clearSession() async {
    _token = null;
    _user = null;
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _userKey);
  }

  String? get themeMode => _box.get(_themeModeKey) as String?;

  Future<void> setThemeMode(String value) => _box.put(_themeModeKey, value);
}
