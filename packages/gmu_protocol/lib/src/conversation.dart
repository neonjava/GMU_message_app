import 'json.dart';
import 'message.dart';

enum ConversationKind { direct, group }

enum MemberRole { owner, admin, member }

class Member {
  const Member({
    required this.userId,
    required this.role,
    this.readSeq = 0,
    this.deliveredSeq = 0,
  });

  factory Member.fromJson(Json json) => Member(
    userId: json.read('userId'),
    role: MemberRole.values.byName(json.read('role')),
    readSeq: json.read('readSeq'),
    deliveredSeq: json.read('deliveredSeq'),
  );

  final String userId;
  final MemberRole role;
  final int readSeq;
  final int deliveredSeq;

  bool get canManage => role != MemberRole.member;

  /// Receipts can arrive out of order, so they only ever move forward.
  Member advance({int read = 0, int delivered = 0}) {
    final newRead = read > readSeq ? read : readSeq;
    var newDelivered = delivered > deliveredSeq ? delivered : deliveredSeq;
    if (newRead > newDelivered) newDelivered = newRead;
    return Member(
      userId: userId,
      role: role,
      readSeq: newRead,
      deliveredSeq: newDelivered,
    );
  }

  Json toJson() => {
    'userId': userId,
    'role': role.name,
    'readSeq': readSeq,
    'deliveredSeq': deliveredSeq,
  };
}

/// A conversation as one particular member sees it.
class Conversation {
  const Conversation({
    required this.id,
    required this.kind,
    required this.members,
    required this.createdAt,
    this.title = '',
    this.topic = '',
    this.isOpen = false,
    this.lastSeq = 0,
    this.unread = 0,
    this.lastMessage,
  });

  factory Conversation.fromJson(Json json) => Conversation(
    id: json.read('id'),
    kind: ConversationKind.values.byName(json.read('kind')),
    members: json.readList('members', Member.fromJson),
    createdAt: json.readTime('createdAt'),
    title: json.read('title'),
    topic: json.read('topic'),
    isOpen: json.read('isOpen'),
    lastSeq: json.read('lastSeq'),
    unread: json.read('unread'),
    lastMessage: json['lastMessage'] == null
        ? null
        : Message.fromJson(json.read('lastMessage')),
  );

  final String id;
  final ConversationKind kind;
  final List<Member> members;
  final DateTime createdAt;

  /// Empty for direct chats: the app shows the other person's name.
  final String title;
  final String topic;

  /// Open groups are listed under Explore and anyone can join them.
  final bool isOpen;
  final int lastSeq;
  final int unread;
  final Message? lastMessage;

  bool get isDirect => kind == ConversationKind.direct;

  Member? member(String userId) {
    for (final member in members) {
      if (member.userId == userId) return member;
    }
    return null;
  }

  Conversation copyWith({
    List<Member>? members,
    int? lastSeq,
    int? unread,
    Message? lastMessage,
  }) => Conversation(
    id: id,
    kind: kind,
    members: members ?? this.members,
    createdAt: createdAt,
    title: title,
    topic: topic,
    isOpen: isOpen,
    lastSeq: lastSeq ?? this.lastSeq,
    unread: unread ?? this.unread,
    lastMessage: lastMessage ?? this.lastMessage,
  );

  Json toJson() => {
    'id': id,
    'kind': kind.name,
    'members': [for (final member in members) member.toJson()],
    'createdAt': encodeTime(createdAt),
    'title': title,
    'topic': topic,
    'isOpen': isOpen,
    'lastSeq': lastSeq,
    'unread': unread,
    'lastMessage': lastMessage?.toJson(),
  };
}

/// An open group as listed under Explore, before joining.
class OpenGroup {
  const OpenGroup({
    required this.id,
    required this.title,
    required this.topic,
    required this.memberCount,
    required this.isMember,
  });

  factory OpenGroup.fromJson(Json json) => OpenGroup(
    id: json.read('id'),
    title: json.read('title'),
    topic: json.read('topic'),
    memberCount: json.read('memberCount'),
    isMember: json.read('isMember'),
  );

  final String id;
  final String title;
  final String topic;
  final int memberCount;
  final bool isMember;

  Json toJson() => {
    'id': id,
    'title': title,
    'topic': topic,
    'memberCount': memberCount,
    'isMember': isMember,
  };
}
