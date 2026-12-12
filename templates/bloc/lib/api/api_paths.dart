/// 全部接口路径常量
abstract final class ApiPaths {
  /// 登录，POST
  static const login = '/auth/login';

  /// 用户列表（分页），GET
  static const userList = '/user/list';

  /// 好友列表，GET
  static const friends = '/user/friends';

  /// 用户详情，GET
  static String userDetail(String id) => '/user/$id';
}
