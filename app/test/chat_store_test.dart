import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/data/chat_store.dart';
import 'package:gmu_message/data/local_store.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import 'support.dart';

void main() {
  late FakeNetwork network;
  late AuthSession asha;
  late AuthSession ravi;

  setUp(() async {
    network = FakeNetwork();
    asha = await network.register('asha');
    ravi = await network.register('ravi');
  });
  tearDown(() => network.close());

  List<String> texts(ChatStore store, String chatId) => [
    for (final message in store.messages(chatId)) message.text,
  ];

  test('a message travels from one device to another', () async {
    final a = openStore(network, asha);
    final r = openStore(network, ravi);
    await untilOnline(a);
    await untilOnline(r);

    final chat = await a.openDirect(ravi.user);
    a.send(chat.id, 'hello');
    expect(a.outgoing(chat.id), hasLength(1), reason: 'shown at once');

    await until(r, () => r.totalUnread == 1);
    expect(texts(r, chat.id), ['hello']);
    expect(r.titleOf(r.conversation(chat.id)!), 'Asha');

    // Ravi's app reported the delivery, and opening the chat reports reading.
    Member raviSeenByAsha() => a.conversation(chat.id)!.member(ravi.user.id)!;
    await until(a, () => raviSeenByAsha().deliveredSeq == 1);
    expect(raviSeenByAsha().readSeq, 0);
    r.markRead(chat.id);
    expect(r.totalUnread, 0);
    await until(a, () => raviSeenByAsha().readSeq == 1);
    expect(a.outgoing(chat.id), isEmpty);
  });

  test('messages written offline go out in order later', () async {
    final a = openStore(network, asha);
    await untilOnline(a);
    final chat = await a.openDirect(ravi.user);
    network.isUp = false;
    await until(a, () => a.status == ConnectionStatus.offline);
    for (final text in ['one', 'two', 'three']) {
      a.send(chat.id, text);
    }
    expect(a.outgoing(chat.id), hasLength(3));

    network.isUp = true;
    a.reconnectNow();
    a.reconnectNow(); // Tapping twice must be harmless.
    await until(a, () => a.outgoing(chat.id).isEmpty);
    expect(texts(a, chat.id), ['one', 'two', 'three']);
  });

  test('a lost reply does not send the message twice', () async {
    final a = openStore(network, asha);
    await untilOnline(a);
    final chat = await a.openDirect(ravi.user);
    network.loseNextReply = true;
    a.send(chat.id, 'only once');
    // The server's own event confirms it, even though the reply was lost.
    await until(a, () => a.outgoing(chat.id).isEmpty);
    final stored = await network.api(ravi).history(chat.id);
    expect(stored.messages, hasLength(1));
  });

  test('a restarted app shows its cache and catches up', () async {
    final disk = MemoryStore();
    final first = openStore(network, asha, local: disk);
    await untilOnline(first);
    final chat = await first.openDirect(ravi.user);
    first.send(chat.id, 'before');
    await until(first, () => first.messages(chat.id).length == 1);
    network.isUp = false;
    first.send(chat.id, 'written offline');

    // The same storage opened by a new process, still without a network.
    final second = openStore(network, asha, local: disk);
    expect(texts(second, chat.id), ['before']);
    expect(second.outgoing(chat.id).single.text, 'written offline');
    final cachedId = second.messages(chat.id).single.id;

    network.isUp = true;
    final reply = await network
        .api(ravi)
        .send(chat.id, id: 'reply-from-ravi-1', text: 'while you were away');
    await network.api(ravi).react(cachedId, '👍');
    second.reconnectNow();
    await untilOnline(second);
    await until(second, () => second.outgoing(chat.id).isEmpty);
    expect(texts(second, chat.id), contains(reply.text));
    expect(texts(second, chat.id), contains('written offline'));
    expect(second.messages(chat.id).first.reactions.values, ['👍']);
  });

  test('refused messages stay visible until discarded', () async {
    final a = openStore(network, asha);
    await untilOnline(a);
    final chat = await a.openDirect(ravi.user);
    await network.api(ravi).setBlocked(asha.user.id, blocked: true);
    a.send(chat.id, 'hello?');
    await until(a, () => a.outgoing(chat.id).single.problem != null);
    final item = a.outgoing(chat.id).single;
    expect(item.problem, 'You cannot message this person');

    await network.api(ravi).setBlocked(asha.user.id, blocked: false);
    a.retry(item);
    await until(a, () => a.outgoing(chat.id).isEmpty);
    expect(texts(a, chat.id), ['hello?']);
  });

  test('history loads page by page without holes', () async {
    final sender = network.api(ravi);
    final chat = await sender.openDirect(asha.user.id);
    late Message first;
    for (var i = 1; i <= 55; i++) {
      final sent = await sender.send(
        chat.id,
        id: 'history-message-$i',
        text: '$i',
      );
      if (i == 1) first = sent;
    }
    final a = openStore(network, asha);
    await untilOnline(a);
    expect(texts(a, chat.id), ['55'], reason: 'only the summary at first');

    // A reaction to something not loaded yet must not leave a gap.
    await sender.react(first.id, '👍');
    await sender.send(chat.id, id: 'history-message-56', text: '56');
    await until(a, () => a.messages(chat.id).length == 2);
    expect(texts(a, chat.id), ['55', '56']);

    await a.loadOlder(chat.id);
    expect(a.messages(chat.id), hasLength(42));
    expect(await a.loadBackTo(chat.id, 1), isTrue);
    expect(texts(a, chat.id), [for (var i = 1; i <= 56; i++) '$i']);
    expect(a.messages(chat.id).first.reactions, isNotEmpty);
    expect(a.hasOlder(chat.id), isFalse);
  });

  test('images are uploaded and then sent', () async {
    final a = openStore(network, asha);
    await untilOnline(a);
    final chat = await a.openDirect(ravi.user);
    a.send(chat.id, 'look', image: onePixelPng);
    await until(a, () => a.messages(chat.id).isNotEmpty);
    final attachment = a.messages(chat.id).single.attachment!;
    expect(await network.api(ravi).download(attachment.id), onePixelPng);
  });

  test('editing, deleting and reacting show up everywhere', () async {
    final a = openStore(network, asha);
    final r = openStore(network, ravi);
    await untilOnline(a);
    await untilOnline(r);
    final chat = await a.openDirect(ravi.user);
    a.send(chat.id, 'helo');
    await until(r, () => r.messages(chat.id).isNotEmpty);

    await a.edit(a.messages(chat.id).single, 'hello');
    await until(r, () => texts(r, chat.id).single == 'hello');
    await r.react(r.messages(chat.id).single, '😂');
    await until(a, () => a.messages(chat.id).single.reactions.isNotEmpty);
    await r.react(r.messages(chat.id).single, '😂');
    expect(r.messages(chat.id).single.reactions, isEmpty);
    await a.delete(a.messages(chat.id).single);
    await until(r, () => r.messages(chat.id).single.isDeleted);
    expect(r.conversation(chat.id)!.lastMessage!.isDeleted, isTrue);
  });

  test('typing and presence come and go', () async {
    final a = openStore(network, asha);
    await untilOnline(a);
    final chat = await a.openDirect(ravi.user);
    a.send(chat.id, 'hi');
    await until(a, () => a.outgoing(chat.id).isEmpty);
    final r = openStore(network, ravi);
    await until(a, () => a.isOnline(ravi.user.id));
    await untilOnline(r);
    r.sendTyping(chat.id);
    await until(a, () => a.typingIn(chat.id).isNotEmpty);
    r.send(chat.id, 'hello');
    await until(a, () => a.typingIn(chat.id).isEmpty);
  });

  test('leaving a group removes it and its messages', () async {
    final disk = MemoryStore();
    final a = openStore(network, asha, local: disk);
    await untilOnline(a);
    final group = await a.createGroup(
      title: 'Lab',
      topic: '',
      isOpen: false,
      members: [ravi.user],
    );
    expect(a.messages(group.id), hasLength(1));
    await a.leave(group.id);
    expect(a.conversations, isEmpty);
    expect(disk.all('message/'), isEmpty);
  });

  test('a joined open group loads what was said before', () async {
    final host = network.api(ravi);
    final club = await host.createGroup(
      title: 'Club',
      topic: '',
      isOpen: true,
      userIds: [],
    );
    await host.send(club.id, id: 'club-message-0001', text: 'welcome');
    final a = openStore(network, asha);
    await untilOnline(a);
    await a.join(club.id);
    expect(a.hasOlder(club.id), isTrue);
    await a.loadOlder(club.id);
    expect(texts(a, club.id), contains('welcome'));
  });

  test('an expired sign-in is reported once', () async {
    var signedOut = 0;
    await network.api(asha).logout();
    openStore(network, asha, onSignedOut: () => signedOut++);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(signedOut, 1);
  });
}
