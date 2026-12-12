import 'package:app_template/core/models/message_models.dart';

/// 页面状态：不可变，配 copyWith
class HomeState {
  const HomeState({this.items = const []});

  final List<ChatMessage> items;

  HomeState copyWith({List<ChatMessage>? items}) => HomeState(items: items ?? this.items);
}
