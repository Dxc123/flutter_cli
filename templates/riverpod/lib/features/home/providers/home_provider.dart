import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app_template/core/error/app_error.dart';
// #nodb-begin
import 'package:app_template/core/models/message_models.dart';
// #nodb-end
import 'package:app_template/features/auth/providers/auth_session_provider.dart';
// #db-begin
import 'home_repository_provider.dart';
// #db-end
import 'models/home_state.dart';

final homeProvider =
    AsyncNotifierProvider.autoDispose<HomeNotifier, HomeState>(HomeNotifier.new);

class HomeNotifier extends AutoDisposeAsyncNotifier<HomeState> {
  @override
  Future<HomeState> build() async {
    // 切换账号时自动重新加载
    final session = ref.watch(authSessionProvider).valueOrNull;
    if (session == null) throw const AppError(AppErrorKind.unauthorized);
    // #db-begin
    final items = await ref.watch(messageLocalDataSourceProvider).recent(session.user.id);
    // #db-end
    // #nodb-begin
    final items = <ChatMessage>[]; // 示例：接入 DataSource 后替换
    // #nodb-end
    return HomeState(items: items);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}
