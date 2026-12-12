// #db-only
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';

/// 打开 / 关闭 Isar。schema 列表由 bootstrap 从 app/data/database_schemas.dart 传入，
/// core 不引用业务 collection。
class DatabaseService extends GetxService {
  DatabaseService._(this.isar);

  final Isar isar;

  static Future<DatabaseService> open(
    List<CollectionSchema<dynamic>> schemas, {
    required String name, // 发布后不能改名
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final isar = await Isar.open(schemas, directory: dir.path, name: name);
    return DatabaseService._(isar);
  }

  @override
  void onClose() {
    isar.close();
    super.onClose();
  }
}
