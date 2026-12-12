// #db-only
import 'package:isar_community/isar.dart';

import 'message/records/message_record.dart';

/// 汇总所有 Isar collection 的 Schema，bootstrap 传给 DatabaseService
const List<CollectionSchema<dynamic>> appSchemas = [MessageRecordSchema];
