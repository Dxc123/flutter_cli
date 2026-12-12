/// 登录 / 会话相关接口路径
class AuthApi {
  AuthApi._();

  /// 账号密码登录，POST
  static const String login = '/auth/login';

  /// 退出登录，POST
  static const String logout = '/auth/logout';
}
