import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/logging/app_logger.dart';
import 'package:app_template/core/models/auth_models.dart';
import 'auth_repository_provider.dart';

/// 全局会话：null 表示未登录。路由守卫监听它做重定向。
final authSessionProvider =
    AsyncNotifierProvider<AuthSessionNotifier, Session?>(AuthSessionNotifier.new);

class AuthSessionNotifier extends AsyncNotifier<Session?> {
  @override
  Future<Session?> build() async {
    final local = ref.read(authLocalDataSourceProvider);
    try {
      final entity = await local.read();
      if (entity == null) return null;
      final session = Session.fromEntity(entity);
      if (session.isValid) return session;
    } catch (error, stack) {
      appLogger.warning('Restore session failed', error, stack);
    }
    await _clearQuietly();
    return null;
  }

  Future<void> signIn({required String account, required String password}) async {
    final entity = await ref
        .read(authRemoteDataSourceProvider)
        .login(account: account, password: password);
    await ref.read(authLocalDataSourceProvider).save(entity);
    state = AsyncData(Session.fromEntity(entity));
  }

  Future<void> signOut() async {
    await _clearQuietly();
    state = const AsyncData(null);
  }

  Future<void> _clearQuietly() async {
    try {
      await ref.read(authLocalDataSourceProvider).clear();
    } catch (error, stack) {
      appLogger.warning('Clear session failed', error, stack);
    }
  }
}
