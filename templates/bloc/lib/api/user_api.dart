import 'package:app_template/models/models.dart';
import 'api_client.dart';
import 'api_paths.dart';

/// 用户模块接口
class UserApi {
  UserApi(this._client);

  final ApiClient _client;

  /// data 为单个对象
  Future<User> getUserDetail(String id) => _client.get(
        ApiPaths.userDetail(id),
        parser: (json) => User.fromJson(json as Map<String, dynamic>),
      );

  /// data 为分页对象
  Future<PageData<User>> getUserList(int page) => _client.get(
        ApiPaths.userList,
        queryParameters: {'page': page},
        parser: (json) => PageData<User>.fromJson(
          json as Map<String, dynamic>,
          (item) => User.fromJson(item as Map<String, dynamic>),
        ),
      );

  /// data 为数组
  Future<List<User>> getFriends() => _client.get(
        ApiPaths.friends,
        parser: (json) => (json as List? ?? [])
            .map((e) => User.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
