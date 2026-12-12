import 'package:flutter/material.dart';

import '../utils/extensions/context_extensions.dart';

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: context.theme.disabledColor),
          const SizedBox(height: 12),
          Text(message ?? context.l10n.commonEmpty),
        ],
      ),
    );
  }
}
