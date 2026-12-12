/// 会话消息（业务模型）
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.content,
    required this.sentAt,
  });

  final String id;
  final String conversationId;
  final String content;
  final DateTime sentAt;
}
