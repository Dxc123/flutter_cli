import 'package:app_template/api/api_exception.dart';
import 'package:app_template/features/auth/repository/auth_repository.dart';
import 'package:app_template/models/models.dart';

/// 测试用 AuthRepository：不访问网络和存储
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.restoredUser, this.loginError});

  final User? restoredUser;
  final ApiException? loginError;

  static const user = User(id: '1', nickName: 'Tester');

  @override
  Future<User?> restore() async => restoredUser;

  @override
  Future<User> login({required String phone, required String password}) async {
    if (loginError != null) throw loginError!;
    return user;
  }

  @override
  Future<void> logout() async {}
}
