import 'dart:convert';

import 'package:get/get.dart';

import 'package:app_template/app/routes/app_pages.dart';
import 'package:app_template/core/logging/app_logger.dart';
import 'package:app_template/core/models/api_auth_entity.dart';
import 'package:app_template/core/models/auth_models.dart';
import 'package:app_template/core/storage/secure_store.dart';

/// 登录会话：恢复、登录、退出；会话失效时统一跳登录页
class AuthService extends GetxService {
  AuthService(this._secureStore);

  final SecureStore _secureStore;

  final session = Rxn<Session>();
  Worker? _sessionWorker;

  bool get isSignedIn => session.value != null;

  @override
  void onInit() {
    super.onInit();
    _sessionWorker = ever<Session?>(session, (value) {
      final route = Get.currentRoute;
      if (value == null && route != Routes.LOGIN && route != Routes.SPLASH) {
        Get.offAllNamed(Routes.LOGIN);
      }
    });
  }

  /// 启动时从 SecureStore 恢复会话
  Future<void> restore() async {
    try {
      final raw = await _secureStore.readSession();
      if (raw == null) return;
      final entity = ApiLoginEntity.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final restored = Session.fromEntity(entity);
      if (restored.isValid) {
        session.value = restored;
      } else {
        await _secureStore.deleteSession();
      }
    } catch (error, stack) {
      appLogger.warning('Restore session failed', error, stack);
      await _secureStore.deleteSession();
    }
  }

  Future<void> signIn(ApiLoginEntity entity) async {
    await _secureStore.writeSession(jsonEncode(entity.toJson()));
    session.value = Session.fromEntity(entity);
  }

  Future<void> signOut() async {
    await _secureStore.deleteSession();
    session.value = null;
  }

  @override
  void onClose() {
    _sessionWorker?.dispose();
    super.onClose();
  }
}
