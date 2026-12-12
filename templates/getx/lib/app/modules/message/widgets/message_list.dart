import 'package:flutter/material.dart';

import 'package:app_template/core/models/message_models.dart';

/// 页面私有组件放 widgets/，不放 views/
class MessageList extends StatelessWidget {
  const MessageList({super.key, required this.items});

  final List<ChatMessage> items;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        return ListTile(
          title: Text(item.content, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(MaterialLocalizations.of(context).formatShortDate(item.sentAt)),
        );
      },
    );
  }
}
