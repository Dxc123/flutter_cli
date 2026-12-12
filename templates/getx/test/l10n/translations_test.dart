import 'package:flutter_test/flutter_test.dart';

import 'package:app_template/l10n/app_translations.dart';
import 'package:app_template/l10n/langs/en_us.dart';

void main() {
  test('所有语言的 key 集合与基准语言 en_US 一致，且没有空文案', () {
    final base = enUS.keys.toSet();
    AppTranslations().keys.forEach((locale, map) {
      expect(map.keys.toSet(), base, reason: '$locale 的 key 与 en_US 不一致');
      for (final entry in map.entries) {
        expect(entry.value.trim(), isNotEmpty, reason: '$locale.${entry.key} 为空');
      }
    });
  });
}
