import 'package:flutter/material.dart';

import 'package:app_template/l10n/app_localizations.dart';

class AppEmptyView extends StatelessWidget {
  const AppEmptyView({super.key, this.message});

  /// 不传时显示通用空状态
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: Theme.of(context).disabledColor),
          const SizedBox(height: 12),
          Text(message ?? AppLocalizations.of(context).commonEmpty),
        ],
      ),
    );
  }
}
