import 'conversation.dart';
import 'json.dart';
import 'message.dart';
import 'user.dart';

export 'json.dart' show Json, JsonRead;

/// What changed since the cursor the device sent.
class SyncPage {
  const SyncPage({
    required this.cursor,
    required this.hasMore,
    required this.conversations,
    required this.users,
    required this.messages,
    required this.blockedIds,
  });

  factory SyncPage.fromJson(Json json) => SyncPage(
    cursor: json.read('cursor'),
    hasMore: json.read('hasMore'),
    conversations: json.readList('conversations', Conversation.fromJson),
    users: json.readList('users', User.fromJson),
    messages: json.readList('messages', Message.fromJson),
    blockedIds: json.read<List<Object?>>('blockedIds').cast<String>(),
  );

  final int cursor;
  final bool hasMore;

  /// Always the full list. It is short, and a full list also tells the device
  /// which conversations it is no longer part of.
  final List<Conversation> conversations;
  final List<User> users;
  final List<Message> messages;
  final List<String> blockedIds;

  Json toJson() => {
    'cursor': cursor,
    'hasMore': hasMore,
    'conversations': [for (final item in conversations) item.toJson()],
    'users': [for (final item in users) item.toJson()],
    'messages': [for (final item in messages) item.toJson()],
    'blockedIds': blockedIds,
  };
}

/// One page of history, oldest first.
class MessagePage {
  const MessagePage({required this.messages, required this.hasMore});

  factory MessagePage.fromJson(Json json) => MessagePage(
    messages: json.readList('messages', Message.fromJson),
    hasMore: json.read('hasMore'),
  );

  final List<Message> messages;
  final bool hasMore;

  Json toJson() => {
    'messages': [for (final item in messages) item.toJson()],
    'hasMore': hasMore,
  };
}
