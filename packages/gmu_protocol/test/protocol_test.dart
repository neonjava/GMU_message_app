import 'dart:convert';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:test/test.dart';

/// Sends a value through real JSON text, as the network would.
Json wire(Json json) => jsonDecode(jsonEncode(json)) as Json;

final _time = DateTime.utc(2026, 12, 29, 9, 30);

final _message = Message(
  id: 'm1',
  conversationId: 'c1',
  seq: 4,
  rev: 90,
  senderId: 'u1',
  kind: MessageKind.image,
  text: 'Lab notes',
  createdAt: _time,
  attachment: const Attachment(
    id: 'a1',
    mimeType: 'image/png',
    size: 512,
    width: 40,
    height: 30,
  ),
  replyToId: 'm0',
  editedAt: _time.add(const Duration(minutes: 1)),
  reactions: const {'u2': '👍'},
);

const _user = User(id: 'u1', username: 'asha', displayName: 'Asha', colour: 3);

void main() {
  group('events survive the wire', () {
    final conversation = Conversation(
      id: 'c1',
      kind: ConversationKind.group,
      title: 'CSE 3rd sem',
      isOpen: true,
      createdAt: _time,
      lastSeq: 4,
      unread: 2,
      lastMessage: _message,
      members: const [
        Member(userId: 'u1', role: MemberRole.owner, readSeq: 4),
        Member(userId: 'u2', role: MemberRole.member),
      ],
    );
    final events = <ServerEvent>[
      const ReadyEvent(onlineIds: ['u1', 'u2']),
      MessageEvent(_message),
      ConversationEvent(conversation, const [_user]),
      const ConversationRemovedEvent('c1'),
      const ReceiptEvent(
        conversationId: 'c1',
        userId: 'u2',
        readSeq: 3,
        deliveredSeq: 4,
      ),
      const TypingEvent(conversationId: 'c1', userId: 'u2'),
      PresenceEvent(userId: 'u2', isOnline: false, lastSeenAt: _time),
      const UserEvent(_user),
    ];
    for (final event in events) {
      test('${event.runtimeType}', () {
        final decoded = ServerEvent.fromJson(wire(event.toJson()));
        expect(decoded.runtimeType, event.runtimeType);
        expect(decoded.toJson(), event.toJson());
      });
    }
  });

  test('sync page survives the wire', () {
    final page = SyncPage(
      cursor: 91,
      hasMore: true,
      conversations: const [],
      users: const [_user],
      messages: [_message],
      blockedIds: const ['u9'],
    );
    expect(SyncPage.fromJson(wire(page.toJson())).toJson(), page.toJson());
  });

  test('an unknown event is reported, not guessed', () {
    expect(() => ServerEvent.fromJson({'type': 'poll'}), throwsFormatException);
  });

  test('a missing field names itself in the error', () {
    expect(
      () => User.fromJson({'id': 'u1'}),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('username'),
        ),
      ),
    );
  });

  test('whole numbers sent as doubles are read as ints', () {
    expect(<String, Object?>{'seq': 3.0}.read<int>('seq'), 3);
  });

  test('receipts never move backwards', () {
    const member = Member(userId: 'u', role: MemberRole.member, readSeq: 5);
    expect(member.advance(read: 3).readSeq, 5);
    expect(member.advance(read: 8).deliveredSeq, 8);
  });

  test('api errors keep their code and message', () {
    const error = ApiError(ErrorCode.conflict, 'That username is taken');
    final decoded = ApiError.fromJson(wire(error.toJson()));
    expect(decoded.code, ErrorCode.conflict);
    expect(decoded.message, error.message);
    expect(ErrorCode.parse('from_the_future'), ErrorCode.internal);
  });

  group('validation', () {
    test('usernames', () {
      expect(Validate.username('asha.k_02'), isNull);
      for (final bad in ['ab', 'Asha', 'a b c', 'a' * 25, 'asha!']) {
        expect(Validate.username(bad), isNotNull, reason: bad);
      }
    });
    test('passwords', () {
      expect(Validate.password('12345678'), isNull);
      expect(Validate.password('1234567'), isNotNull);
      expect(Validate.password('x' * 129), isNotNull);
    });
    test('names must not be blank', () {
      expect(Validate.displayName('  '), isNotNull);
      expect(Validate.groupTitle('Robotics'), isNull);
    });
  });
}
