import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../l10n/locale_keys.dart';

class AppEmptyView extends StatelessWidget {
  const AppEmptyView({super.key, this.message});

  /// 已翻译的文案，不传时显示通用空状态
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: Theme.of(context).disabledColor),
          const SizedBox(height: 12),
          Text(message ?? LocaleKeys.commonEmpty.tr),
        ],
      ),
    );
  }
}
