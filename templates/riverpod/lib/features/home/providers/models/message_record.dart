// #db-only
import 'package:isar_plus/isar_plus.dart';

import 'package:app_template/core/models/message_models.dart';

part 'message_record.g.dart';

/// 本地实体（Isar collection）：与接口实体分开，只在 LocalDataSource 中使用
@collection
class MessageRecord {
  MessageRecord({
    required this.id,
    required this.messageId,
    required this.ownerId,
    required this.conversationId,
    required this.content,
    required this.sentAt,
  });

  final int id;

  @Index(unique: true)
  final String messageId;

  /// 当前账号，切换账号不串数据
  @Index()
  final String ownerId;

  @Index()
  final String conversationId;

  final String content;

  final DateTime sentAt;

  ChatMessage toModel() => ChatMessage(
        id: messageId,
        conversationId: conversationId,
        content: content,
        sentAt: sentAt,
      );
}
