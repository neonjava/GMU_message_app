import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'support.dart';

void main() {
  late TestServer server;
  late TestUser asha;
  late TestUser ravi;
  late Conversation chat;

  setUp(() async {
    server = await TestServer.start();
    asha = await server.user('asha');
    ravi = await server.user('ravi');
    chat = await asha.direct(ravi);
    await asha.send(chat, 'hello');
  });

  TestSocket open() => TestSocket(
    WebSocketChannel.connect(server.uri('/v1/ws').replace(scheme: 'ws')),
  );

  test('a socket without a valid token is closed', () async {
    final wrongToken = open()..add(ClientFrame.auth('made up'));
    await wrongToken.closed;
    final noToken = open()..add(ClientFrame.typing(chat.id));
    await noToken.closed;
    expect(wrongToken.events, isEmpty);
    expect(noToken.events, isEmpty);
  });

  test('presence follows the last open connection', () async {
    final watcher = await asha.connect();
    final phone = await ravi.connect();
    expect((await watcher.next<PresenceEvent>()).isOnline, isTrue);
    final laptop = await ravi.connect();
    await phone.close();
    await laptop.close();
    final offline = await watcher.next<PresenceEvent>();
    expect(offline.isOnline, isFalse);
    expect(offline.lastSeenAt, isNotNull);
    expect(watcher.events.whereType<PresenceEvent>(), isEmpty);
  });

  test('typing reaches the other person only', () async {
    final a = await asha.connect();
    final b = await ravi.connect();
    a.add(ClientFrame.typing(chat.id));
    expect((await b.next<TypingEvent>()).userId, asha.id);
    expect(a.events.whereType<TypingEvent>(), isEmpty);
  });

  test('typing in a chat you are not in does no harm', () async {
    final a = await asha.connect();
    a.add(ClientFrame.typing('someone-elses-chat'));
    await ravi.send(chat, 'still connected?');
    expect((await a.next<MessageEvent>()).message.text, 'still connected?');
  });

  test('blocking hides presence', () async {
    final a = await asha.connect();
    await ravi.connect();
    await a.next<PresenceEvent>();
    await asha.put('/v1/users/${ravi.id}/block', {'blocked': true});
    expect((await a.next<PresenceEvent>()).isOnline, isFalse);
  });

  test('all of your devices get your own messages', () async {
    final phone = await asha.connect();
    final laptop = await asha.connect();
    await asha.send(chat, 'from the phone');
    for (final device in [phone, laptop]) {
      expect((await device.next<MessageEvent>()).message.senderId, asha.id);
    }
  });

  test('logs hold no search text and no tokens', () async {
    await asha.list('/v1/search?q=confidential');
    expect(server.logs, isNotEmpty);
    expect(server.logs.join(), isNot(contains('confidential')));
    expect(server.logs.join(), isNot(contains(asha.token)));
  });
}
