// #db-only
import 'package:isar_plus/isar_plus.dart';

import 'package:app_template/core/models/message_models.dart';
import '../models/message_record.dart';

/// 只有 LocalDataSource 访问 Isar；Provider、Page 不 import isar_plus
class MessageLocalDataSource {
  MessageLocalDataSource(this._isar);

  final Isar _isar;

  Future<List<ChatMessage>> recent(String ownerId, {int limit = 50}) async {
    final records = await _isar.messageRecords
        .where()
        .ownerIdEqualTo(ownerId)
        .sortBySentAtDesc()
        .findAllAsync(limit: limit);
    return records.map((r) => r.toModel()).toList();
  }

  Future<void> saveAll(List<MessageRecord> records) =>
      _isar.writeAsync((isar) => isar.messageRecords.putAll(records));
}
