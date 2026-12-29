import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/data/chat_store.dart';
import 'package:gmu_message/data/local_store.dart';
import 'package:gmu_message/demo/demo_backend.dart';

import 'support.dart';

void main() {
  test('the demo has conversations and answers back', () async {
    final demo = await DemoBackend.start(drawPicture: () async => onePixelPng);
    final store = ChatStore(
      api: demo.signedInAs(demo.guest),
      meId: demo.guest.user.id,
      local: MemoryStore(),
      onSignedOut: () => fail('The demo signed itself out'),
    );
    await untilOnline(store);
    expect(store.conversations, hasLength(5));
    expect(store.totalUnread, 3);
    expect(await store.api.openGroups(''), hasLength(3));

    final ruthwin = store.conversations.firstWhere(
      (chat) => store.titleOf(chat) == 'Ruthwin',
    );
    expect(store.isOnline(store.other(ruthwin).id), isTrue);
    store.send(ruthwin.id, 'hello there');
    await until(store, () => store.typingIn(ruthwin.id).isNotEmpty);
    await until(
      store,
      () => store.messages(ruthwin.id).last.text.startsWith('Hey!'),
    );
    store.dispose();
    await demo.close();
  });
}
