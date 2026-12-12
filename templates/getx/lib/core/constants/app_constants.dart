/// 与环境无关的全局常量
abstract final class AppConstants {
  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 20);
  // #db-begin

  /// 本地数据库名，发布后不能改名
  static const databaseName = 'app';
  // #db-end
}
