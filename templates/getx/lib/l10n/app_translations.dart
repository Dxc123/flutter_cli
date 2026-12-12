import 'package:get/get.dart';

import 'langs/en_us.dart';
import 'langs/zh_cn.dart';
import 'langs/zh_tw.dart';

class AppTranslations extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {
        'en_US': enUS,
        'zh_CN': zhCN,
        'zh_TW': zhTW,
        'zh_HK': zhTW, // 繁体地区显式指向同一份，避免落到 zh_CN
      };
}
