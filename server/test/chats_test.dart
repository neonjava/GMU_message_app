import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestServer server;
  late TestUser asha;
  late TestUser ravi;
  late TestUser meera;

  setUp(() async {
    server = await TestServer.start();
    asha = await server.user('asha');
    ravi = await server.user('ravi');
    meera = await server.user('meera');
  });

  group('direct chats', () {
    test('are shared by both people', () async {
      expect((await asha.direct(ravi)).id, (await ravi.direct(asha)).id);
      await expectLater(asha.direct(asha), failsWith(ErrorCode.invalid));
    });

    test('stay hidden from the other person until used', () async {
      final chat = await asha.direct(ravi);
      expect((await asha.sync()).conversations, hasLength(1));
      expect((await ravi.sync()).conversations, isEmpty);

      final socket = await ravi.connect();
      await asha.send(chat, 'hello');
      final event = await socket.next<ConversationEvent>();
      expect(event.conversation.unread, 1);
      expect((await socket.next<MessageEvent>()).message.text, 'hello');
    });

    test('are closed to outsiders', () async {
      final chat = await asha.direct(ravi);
      final message = await asha.send(chat, 'private');
      for (final attempt in <Future<Object?> Function()>[
        () => meera.history(chat),
        () => meera.send(chat, 'hi'),
        () => meera.put('/v1/messages/${message.id}', {'text': 'x'}),
        () => meera.put('/v1/messages/${message.id}/reaction', {'emoji': '👍'}),
        () => meera.delete('/v1/messages/${message.id}'),
        () => meera.post('/v1/conversations/${chat.id}/join'),
      ]) {
        await expectLater(attempt(), failsWith(ErrorCode.notFound));
      }
      expect(await meera.list('/v1/search?q=private'), isEmpty);
    });

    test('stop working after a block, in both directions', () async {
      final chat = await asha.direct(ravi);
      await asha.send(chat, 'hello');
      await asha.put('/v1/users/${ravi.id}/block', {'blocked': true});
      await expectLater(ravi.send(chat, 'hi'), failsWith(ErrorCode.forbidden));
      await expectLater(asha.send(chat, 'hi'), failsWith(ErrorCode.forbidden));
      await expectLater(
        ravi.group('Trap', members: [asha]),
        failsWith(ErrorCode.forbidden),
      );
      expect(await ravi.list('/v1/users?q=asha'), isEmpty);
      expect((await asha.sync()).blockedIds, [ravi.id]);
      expect((await ravi.sync()).blockedIds, isEmpty);

      await asha.put('/v1/users/${ravi.id}/block', {'blocked': false});
      await ravi.send(chat, 'hi again');
    });
  });

  group('messages', () {
    test('sending the same id twice stores one message', () async {
      final chat = await asha.direct(ravi);
      final id = freshId();
      final first = await asha.send(chat, 'once', id: id);
      final second = await asha.send(chat, 'once', id: id);
      expect(second.seq, first.seq);
      expect((await ravi.history(chat)).messages, hasLength(1));
      await expectLater(
        ravi.send(chat, 'mine now', id: id),
        failsWith(ErrorCode.conflict),
      );
    });

    test('empty and oversized text is refused', () async {
      final chat = await asha.direct(ravi);
      await expectLater(asha.send(chat, '  '), failsWith(ErrorCode.invalid));
      await expectLater(
        asha.send(chat, 'x' * (Limits.messageMax + 1)),
        failsWith(ErrorCode.invalid),
      );
      await expectLater(
        asha.send(chat, 'x' * 70000),
        failsWith(ErrorCode.tooLarge),
      );
    });

    test('history is paged from newest to oldest', () async {
      final chat = await asha.direct(ravi);
      for (var i = 1; i <= 5; i++) {
        await asha.send(chat, '$i');
      }
      final latest = await ravi.history(chat, '?limit=2');
      expect(latest.messages.map((m) => m.text), ['4', '5']);
      expect(latest.hasMore, isTrue);
      final older = await ravi.history(chat, '?limit=3&before=4');
      expect(older.messages.map((m) => m.text), ['1', '2', '3']);
      expect(older.hasMore, isFalse);
    });

    test('can be edited by their author', () async {
      final chat = await asha.direct(ravi);
      final message = await asha.send(chat, 'helo');
      final socket = await ravi.connect();
      await asha.put('/v1/messages/${message.id}', {'text': 'hello'});
      final edited = (await socket.next<MessageEvent>()).message;
      expect(edited.text, 'hello');
      expect(edited.editedAt, isNotNull);
      expect(edited.rev, greaterThan(message.rev));
      expect(edited.seq, message.seq);
      await expectLater(
        ravi.put('/v1/messages/${message.id}', {'text': 'no'}),
        failsWith(ErrorCode.forbidden),
      );
    });

    test('deleting removes the text for good', () async {
      final chat = await asha.direct(ravi);
      final message = await asha.send(chat, 'oops');
      await ravi.put('/v1/messages/${message.id}/reaction', {'emoji': '😂'});
      await expectLater(
        ravi.delete('/v1/messages/${message.id}'),
        failsWith(ErrorCode.forbidden),
      );
      await asha.delete('/v1/messages/${message.id}');
      final left = (await ravi.history(chat)).messages.single;
      expect(left.isDeleted, isTrue);
      expect(left.text, isEmpty);
      expect(left.reactions, isEmpty);
      expect(await asha.list('/v1/search?q=oops'), isEmpty);
    });

    test('take one reaction per person, from a fixed set', () async {
      final chat = await asha.direct(ravi);
      final message = await asha.send(chat, 'exam moved');
      Future<Message> react(String? emoji) async => Message.fromJson(
        await ravi.put('/v1/messages/${message.id}/reaction', {'emoji': emoji}),
      );
      await react('👍');
      expect((await react('❤️')).reactions, {ravi.id: '❤️'});
      expect((await react(null)).reactions, isEmpty);
      await expectLater(react('spam text'), failsWith(ErrorCode.invalid));
    });

    test('replies must stay inside the conversation', () async {
      final chat = await asha.direct(ravi);
      final other = await asha.direct(meera);
      final message = await asha.send(chat, 'question');
      final reply = await ravi.send(chat, 'answer', replyToId: message.id);
      expect(reply.replyToId, message.id);
      await expectLater(
        asha.send(other, 'leak', replyToId: message.id),
        failsWith(ErrorCode.notFound),
      );
    });

    test('search covers your own conversations', () async {
      final chat = await asha.direct(ravi);
      await asha.send(chat, 'DBMS lab is at 100% capacity');
      expect(await ravi.list('/v1/search?q=dbms'), hasLength(1));
      expect(await ravi.list('/v1/search?q=100%25'), hasLength(1));
      expect(await ravi.list('/v1/search?q=1%25c'), isEmpty);
    });
  });

  group('groups', () {
    test('hide earlier messages from people added later', () async {
      final group = await asha.group('Project', members: [ravi]);
      await asha.send(group, 'secret plan');
      await asha.post('/v1/conversations/${group.id}/members', {
        'userIds': [meera.id],
      });
      await asha.send(group, 'welcome');
      final seen = (await meera.history(group)).messages;
      expect(seen.map((m) => m.text), ['Asha added Meera', 'welcome']);
      expect(await meera.list('/v1/search?q=secret'), isEmpty);
      expect(
        (await meera.sync(1)).messages.map((m) => m.text),
        isNot(contains('secret plan')),
      );
    });

    test('can be open, listed and joined by anyone', () async {
      final club = await asha.group('Robotics', isOpen: true);
      await asha.group('Private');
      await asha.send(club, 'first meet on Friday');
      final listed = await meera.list('/v1/open-groups?q=');
      final group = OpenGroup.fromJson(listed.single! as Json);
      expect(group.title, 'Robotics');
      expect(group.isMember, isFalse);

      await meera.post('/v1/conversations/${club.id}/join');
      final texts = (await meera.history(club)).messages.map((m) => m.text);
      expect(texts, contains('first meet on Friday'));
      expect((await meera.sync()).conversations.single.unread, 0);
    });

    test('are run by their owner and admins', () async {
      final group = await asha.group('Lab', members: [ravi, meera]);
      final path = '/v1/conversations/${group.id}';
      await expectLater(
        ravi.delete('$path/members/${meera.id}'),
        failsWith(ErrorCode.forbidden),
      );
      await expectLater(
        ravi.put('$path/members/${ravi.id}', {'role': 'admin'}),
        failsWith(ErrorCode.forbidden),
      );
      await asha.put('$path/members/${ravi.id}', {'role': 'admin'});
      await expectLater(
        ravi.delete('$path/members/${asha.id}'),
        failsWith(ErrorCode.forbidden),
      );
      await ravi.put(path, {'title': 'Lab B', 'topic': 't', 'isOpen': false});

      final socket = await meera.connect();
      await ravi.delete('$path/members/${meera.id}');
      expect(
        (await socket.next<ConversationRemovedEvent>()).conversationId,
        group.id,
      );
      await expectLater(meera.history(group), failsWith(ErrorCode.notFound));
    });

    test('pass to an admin when the owner leaves', () async {
      final group = await asha.group('Lab', members: [ravi, meera]);
      final path = '/v1/conversations/${group.id}';
      await asha.put('$path/members/${meera.id}', {'role': 'admin'});
      await asha.post('$path/leave');
      final left = (await ravi.sync()).conversations.single;
      expect(left.member(meera.id)!.role, MemberRole.owner);
      expect(left.member(asha.id), isNull);
    });

    test('disappear with their last member', () async {
      final group = await asha.group('Solo', isOpen: true);
      await asha.post('/v1/conversations/${group.id}/leave');
      expect(await ravi.list('/v1/open-groups?q='), isEmpty);
    });
  });

  group('receipts', () {
    test('move from delivered to read', () async {
      final chat = await asha.direct(ravi);
      final sender = await asha.connect();
      final message = await asha.send(chat, 'hello');
      final reader = await ravi.connect();
      reader.add(ClientFrame.delivered(chat.id, message.seq));
      final delivered = await sender.next<ReceiptEvent>();
      expect(delivered.userId, ravi.id);
      expect((delivered.deliveredSeq, delivered.readSeq), (1, 0));

      expect((await ravi.sync()).conversations.single.unread, 1);
      await ravi.post('/v1/conversations/${chat.id}/read', {'seq': 999});
      expect((await sender.next<ReceiptEvent>()).readSeq, 1);
      expect((await ravi.sync()).conversations.single.unread, 0);
    });
  });

  test('sync returns exactly what changed while away', () async {
    final chat = await asha.direct(ravi);
    final first = await asha.send(chat, 'one');
    await asha.send(chat, 'two');
    final cursor = (await ravi.sync()).cursor;
    expect((await ravi.sync(cursor)).messages, isEmpty);

    await asha.send(chat, 'three');
    await asha.put('/v1/messages/${first.id}', {'text': 'one, edited'});
    final page = await ravi.sync(cursor);
    expect(page.messages.map((m) => m.text), ['three', 'one, edited']);
    expect(page.hasMore, isFalse);
  });

  test('everything survives a restart', () async {
    final chat = await asha.direct(ravi);
    await asha.send(chat, 'still here');
    await server.restart();
    expect((await ravi.history(chat)).messages.single.text, 'still here');
  });
}
