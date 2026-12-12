import 'package:app_template/api/user_api.dart';
import 'package:app_template/models/models.dart';

class HomeRepository {
  HomeRepository(this._userApi);

  final UserApi _userApi;

  Future<PageData<User>> fetchUsers({required int page}) => _userApi.getUserList(page);
}
