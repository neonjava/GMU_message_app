import 'conversation.dart';
import 'json.dart';
import 'message.dart';
import 'user.dart';

/// Everything the server pushes over the WebSocket.
///
/// The class is sealed, so a `switch` that forgets a new event type is a
/// compile error in the app.
sealed class ServerEvent {
  const ServerEvent();

  static ServerEvent fromJson(Json json) => switch (json['type']) {
    'ready' => ReadyEvent(
      onlineIds: json.read<List<Object?>>('onlineIds').cast<String>(),
    ),
    'message' => MessageEvent(Message.fromJson(json.read('message'))),
    'conversation' => ConversationEvent(
      Conversation.fromJson(json.read('conversation')),
      json.readList('users', User.fromJson),
    ),
    'conversationRemoved' => ConversationRemovedEvent(
      json.read('conversationId'),
    ),
    'receipt' => ReceiptEvent(
      conversationId: json.read('conversationId'),
      userId: json.read('userId'),
      readSeq: json.read('readSeq'),
      deliveredSeq: json.read('deliveredSeq'),
    ),
    'typing' => TypingEvent(
      conversationId: json.read('conversationId'),
      userId: json.read('userId'),
    ),
    'presence' => PresenceEvent(
      userId: json.read('userId'),
      isOnline: json.read('isOnline'),
      lastSeenAt: json.readTimeOrNull('lastSeenAt'),
    ),
    'user' => UserEvent(User.fromJson(json.read('user'))),
    final type => throw FormatException('Unknown event type: $type'),
  };

  Json toJson();
}

/// Sent once the socket is signed in. The app syncs after this, not before,
/// so nothing sent in between can be missed.
class ReadyEvent extends ServerEvent {
  const ReadyEvent({required this.onlineIds});

  final List<String> onlineIds;

  @override
  Json toJson() => {'type': 'ready', 'onlineIds': onlineIds};
}

/// A new message, or a new version of one: edited, reacted to or deleted.
class MessageEvent extends ServerEvent {
  const MessageEvent(this.message);

  final Message message;

  @override
  Json toJson() => {'type': 'message', 'message': message.toJson()};
}

class ConversationEvent extends ServerEvent {
  const ConversationEvent(this.conversation, this.users);

  final Conversation conversation;

  /// Profiles of the members, who may be new to this device.
  final List<User> users;

  @override
  Json toJson() => {
    'type': 'conversation',
    'conversation': conversation.toJson(),
    'users': [for (final user in users) user.toJson()],
  };
}

class ConversationRemovedEvent extends ServerEvent {
  const ConversationRemovedEvent(this.conversationId);

  final String conversationId;

  @override
  Json toJson() => {
    'type': 'conversationRemoved',
    'conversationId': conversationId,
  };
}

class ReceiptEvent extends ServerEvent {
  const ReceiptEvent({
    required this.conversationId,
    required this.userId,
    required this.readSeq,
    required this.deliveredSeq,
  });

  final String conversationId;
  final String userId;
  final int readSeq;
  final int deliveredSeq;

  @override
  Json toJson() => {
    'type': 'receipt',
    'conversationId': conversationId,
    'userId': userId,
    'readSeq': readSeq,
    'deliveredSeq': deliveredSeq,
  };
}

class TypingEvent extends ServerEvent {
  const TypingEvent({required this.conversationId, required this.userId});

  final String conversationId;
  final String userId;

  @override
  Json toJson() => {
    'type': 'typing',
    'conversationId': conversationId,
    'userId': userId,
  };
}

class PresenceEvent extends ServerEvent {
  const PresenceEvent({
    required this.userId,
    required this.isOnline,
    this.lastSeenAt,
  });

  final String userId;
  final bool isOnline;
  final DateTime? lastSeenAt;

  @override
  Json toJson() => {
    'type': 'presence',
    'userId': userId,
    'isOnline': isOnline,
    'lastSeenAt': encodeTime(lastSeenAt),
  };
}

class UserEvent extends ServerEvent {
  const UserEvent(this.user);

  final User user;

  @override
  Json toJson() => {'type': 'user', 'user': user.toJson()};
}

/// The few things a device sends over the socket. Everything that must not be
/// lost goes over HTTP instead, where it gets a reply.
abstract final class ClientFrame {
  static Json auth(String token) => {'type': 'auth', 'token': token};

  static Json typing(String conversationId) => {
    'type': 'typing',
    'conversationId': conversationId,
  };

  static Json delivered(String conversationId, int seq) => {
    'type': 'delivered',
    'conversationId': conversationId,
    'seq': seq,
  };
}
