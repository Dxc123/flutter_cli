import 'package:flutter_test/flutter_test.dart';

import 'package:app_template/models/models.dart';

void main() {
  group('User', () {
    test('fromJson 处理类型转换、默认值和未知枚举', () {
      final user = User.fromJson({
        'id': 42,
        'nick_name': 'Tom',
        'is_vip': 1,
        'gender': 9,
        'created_at': 1700000000,
      });

      expect(user.id, '42');
      expect(user.nickName, 'Tom');
      expect(user.isVip, isTrue);
      expect(user.gender, UserGender.unknown);
      expect(user.age, 0);
      expect(user.tags, isEmpty);
      expect(user.createdAt, DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000));
    });

    test('toJson 使用后端字段名，不输出 null 和本地字段', () {
      const user = User(id: '1', nickName: 'Tom', isSelected: true);
      final json = user.toJson();

      expect(json['nick_name'], 'Tom');
      expect(json['is_vip'], 0);
      expect(json.containsKey('avatar_url'), isFalse);
      expect(json.containsKey('isSelected'), isFalse);
    });
  });
}
