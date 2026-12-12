import 'package:get/get.dart';

// #db-begin
import 'package:app_template/app/data/message/message_local_data_source.dart';
// #db-end
import 'package:app_template/app/services/auth_service.dart';
import 'package:app_template/core/error/app_error.dart';
import 'package:app_template/core/logging/app_logger.dart';
// #nodb-begin
import 'package:app_template/core/models/message_models.dart';
// #nodb-end
import '../models/message_state.dart';

class MessageController extends GetxController with StateMixin<MessageState> {
  MessageController({
    required this.auth,
    // #db-begin
    required this.localDataSource,
    // #db-end
  });

  final AuthService auth;
  // #db-begin
  final MessageLocalDataSource localDataSource;
  // #db-end

  int _generation = 0;
  Worker? _sessionWorker;

  @override
  void onInit() {
    super.onInit();
    _sessionWorker = ever(auth.session, (_) => refreshMessages()); // 切换账号自动重新加载
    refreshMessages();
  }

  Future<void> refreshMessages() async {
    final generation = ++_generation;
    change(state, status: RxStatus.loading());
    try {
      // #db-begin
      final ownerId = auth.session.value?.user.id ?? '';
      final items = await localDataSource.recent(ownerId);
      // #db-end
      // #nodb-begin
      final items = <ChatMessage>[]; // 示例：接入 app/data/message 的 DataSource 后替换
      // #nodb-end
      if (generation != _generation) return; // 过期结果直接丢弃
      change(
        MessageState(items: items),
        status: items.isEmpty ? RxStatus.empty() : RxStatus.success(),
      );
    } catch (error, stack) {
      if (generation != _generation) return;
      appLogger.warning('Load messages failed', error, stack);
      final kind = error is AppError ? error.kind : AppErrorKind.unknown;
      change(state, status: RxStatus.error(kind.name));
    }
  }

  @override
  void onClose() {
    ++_generation; // 销毁后作废进行中的请求
    _sessionWorker?.dispose();
    super.onClose();
  }
}
