// #db-only
import 'package:isar_community/isar.dart';

import 'package:app_template/core/models/message_models.dart';
import 'records/message_record.dart';

/// 只有 LocalDataSource 访问 Isar；Controller、View、Service 不 import isar_community
class MessageLocalDataSource {
  MessageLocalDataSource(this._isar);

  final Isar _isar;

  Future<List<ChatMessage>> recent(String ownerId, {int limit = 50}) async {
    final records = await _isar.messageRecords
        .filter()
        .ownerIdEqualTo(ownerId)
        .sortBySentAtDesc()
        .limit(limit)
        .findAll();
    return records.map((r) => r.toModel()).toList();
  }

  Future<void> saveAll(List<MessageRecord> records) =>
      _isar.writeTxn(() => _isar.messageRecords.putAll(records));

  Future<void> clearOwner(String ownerId) => _isar.writeTxn(
        () => _isar.messageRecords.filter().ownerIdEqualTo(ownerId).deleteAll(),
      );
}
