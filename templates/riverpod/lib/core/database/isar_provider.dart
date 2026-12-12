// #db-only
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_plus/isar_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../constants/app_constants.dart';

/// 数据库实例：默认抛异常，在 bootstrap 中打开后 override
final isarProvider = Provider<Isar>(
  (ref) => throw StateError('isarProvider must be overridden in bootstrap'),
);

/// 打开数据库。schema 列表由 bootstrap 传入，core 不引用业务 collection。
Future<Isar> openAppDatabase(List<IsarGeneratedSchema> schemas) async {
  final dir = await getApplicationDocumentsDirectory();
  return Isar.openAsync(
    schemas: schemas,
    directory: dir.path,
    name: AppConstants.databaseName,
  );
}
