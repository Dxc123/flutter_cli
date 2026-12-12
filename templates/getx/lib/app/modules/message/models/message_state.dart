import 'package:app_template/core/models/message_models.dart';

/// 页面状态：不可变，配 copyWith
class MessageState {
  const MessageState({this.items = const []});

  final List<ChatMessage> items;

  MessageState copyWith({List<ChatMessage>? items}) =>
      MessageState(items: items ?? this.items);
}
