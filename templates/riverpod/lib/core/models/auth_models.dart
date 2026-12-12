import 'api_auth_entity.dart';

/// 业务模型：非空字段、有默认值，只从实体取值，不写协议字段 key
class UserProfile {
  const UserProfile({required this.id, this.nickName = '', this.avatar = ''});

  factory UserProfile.fromEntity(ApiUserEntity? entity) => UserProfile(
        id: entity?.id ?? '',
        nickName: entity?.nickName ?? '',
        avatar: entity?.avatar ?? '',
      );

  final String id;
  final String nickName;
  final String avatar;
}

/// 登录会话
class Session {
  const Session({required this.token, required this.user});

  factory Session.fromEntity(ApiLoginEntity entity) => Session(
        token: entity.token ?? '',
        user: UserProfile.fromEntity(entity.user),
      );

  final String token;
  final UserProfile user;

  bool get isValid => token.isNotEmpty;
}
