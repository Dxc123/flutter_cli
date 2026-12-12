// #db-only
import 'package:isar_community/isar.dart';

import 'package:app_template/core/models/message_models.dart';

part 'message_record.g.dart';

/// Isar collection 只放在 `app/data/<domain>/records/`，类名 XxxRecord
@collection
class MessageRecord {
  Id id = Isar.autoIncrement;

  @Index(unique: true, replace: true)
  late String messageId;

  /// 当前账号，切换账号不串数据
  @Index()
  late String ownerId;

  @Index()
  late String conversationId;

  late String content;

  late DateTime sentAt;

  ChatMessage toModel() => ChatMessage(
        id: messageId,
        conversationId: conversationId,
        content: content,
        sentAt: sentAt,
      );
}
