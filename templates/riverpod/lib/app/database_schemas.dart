// #db-only
import 'package:isar_plus/isar_plus.dart';

import 'package:app_template/features/home/providers/models/message_record.dart';

/// 汇总所有 Isar collection 的 Schema，由 bootstrap 传给 openAppDatabase
final List<IsarGeneratedSchema> appSchemas = [MessageRecordSchema];
