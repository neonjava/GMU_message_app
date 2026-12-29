import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:gmu_server/gmu_server.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('password hashing', () {
    final hasher = PasswordHasher(memoryKiB: 64, iterations: 1);

    test('accepts the right password only', () async {
      final hash = await hasher.hash('correct horse');
      expect(await hasher.verify('correct horse', hash), isTrue);
      expect(await hasher.verify('wrong horse', hash), isFalse);
      expect(hash, isNot(contains('correct')));
    });

    test('salts every hash', () async {
      expect(await hasher.hash('same'), isNot(await hasher.hash('same')));
    });

    test('still verifies after the cost is raised', () async {
      final old = await hasher.hash('correct horse');
      final stronger = PasswordHasher(memoryKiB: 128, iterations: 2);
      expect(await stronger.verify('correct horse', old), isTrue);
    });

    test('a damaged hash never matches', () async {
      expect(await hasher.verify('', ''), isFalse);
    });
  });

  test('sign up, sign out and sign in again', () async {
    final server = await TestServer.start();
    final asha = await server.user('asha');
    expect((await asha.sync()).users.single.username, 'asha');

    await asha.post('/v1/auth/logout');
    await expectLater(asha.sync(), failsWith(ErrorCode.unauthenticated));

    final again = AuthSession.fromJson(
      await asha.post('/v1/auth/login', {
        'username': 'asha',
        'password': 'correct horse',
      }),
    );
    expect(again.user.id, asha.id);
    expect(again.token, isNot(asha.token));
  });

  test('a wrong name and a wrong password look the same', () async {
    final server = await TestServer.start();
    final asha = await server.user('asha');
    Future<String> attempt(String username) async {
      final response = await asha.raw('POST', '/v1/auth/login', {
        'username': username,
        'password': 'not the password',
      });
      expect(response.statusCode, 401);
      return response.body;
    }

    expect(await attempt('asha'), await attempt('nobody'));
  });

  test('usernames are unique and checked by the server', () async {
    final server = await TestServer.start();
    await server.user('asha');
    await expectLater(server.user('asha'), failsWith(ErrorCode.conflict));
    await expectLater(server.user('no spaces'), failsWith(ErrorCode.invalid));
  });

  test('password guessing runs into a limit', () async {
    final server = await TestServer.start();
    final guest = TestUser.anonymous(server);
    final codes = <int>[];
    for (var i = 0; i < 12; i++) {
      final response = await guest.raw('POST', '/v1/auth/login', {
        'username': 'asha',
        // Too long to be hashed, which keeps this test quick.
        'password': 'x' * 200,
      });
      codes.add(response.statusCode);
    }
    expect(codes.take(10), everyElement(401));
    expect(codes.last, 429);
  });

  test('changing the password signs out other devices', () async {
    final server = await TestServer.start();
    final phone = await server.user('asha');
    final session = AuthSession.fromJson(
      await phone.post('/v1/auth/login', {
        'username': 'asha',
        'password': 'correct horse',
      }),
    );
    final laptop = TestUser(server, session.token, session.user);
    final laptopSocket = await laptop.connect();

    await expectLater(
      phone.post('/v1/me/password', {'current': 'nope', 'next': 'battery 12'}),
      failsWith(ErrorCode.forbidden),
    );
    await phone.post('/v1/me/password', {
      'current': 'correct horse',
      'next': 'battery staple',
    });

    await laptopSocket.closed;
    await expectLater(laptop.sync(), failsWith(ErrorCode.unauthenticated));
    await phone.sync();
  });

  test('profile changes reach the people you talk to', () async {
    final server = await TestServer.start();
    final asha = await server.user('asha');
    final ravi = await server.user('ravi');
    await asha.group('Lab', members: [ravi]);
    final socket = await ravi.connect();
    await asha.put('/v1/me', {
      'displayName': 'Asha K',
      'headline': 'Designer',
      'about': 'Out for coffee',
      'colour': 99,
    });
    final user = (await socket.next<UserEvent>()).user;
    expect(user.displayName, 'Asha K');
    expect(user.colour, Limits.colourCount - 1);
  });

  test('search finds people by name or headline', () async {
    final server = await TestServer.start();
    final asha = await server.user('asha');
    await server.user('ravi');
    Future<int> count(String query) async =>
        (await asha.list('/v1/users?q=$query')).length;
    expect(await count('rav'), 1);
    expect(await count('engineer'), 1, reason: 'never lists yourself');
    expect(await count('r'), 0, reason: 'one letter is too vague');
    expect(await count('%25%25'), 0, reason: 'wildcards are plain text');
  });

  test('deleting an account removes what is personal', () async {
    final server = await TestServer.start();
    final asha = await server.user('asha');
    final ravi = await server.user('ravi');
    final chat = await asha.direct(ravi);
    await asha.send(chat, 'hello');
    final group = await asha.group('Lab', members: [ravi]);
    await asha.post('/v1/me/delete', {'password': 'correct horse'});

    await expectLater(asha.sync(), failsWith(ErrorCode.unauthenticated));
    final page = await ravi.sync();
    final gone = page.users.singleWhere((user) => user.id == asha.id);
    expect(gone.isDeleted, isTrue);
    expect(gone.username, isEmpty);
    expect(gone.displayName, 'Deleted account');
    expect(
      page.conversations.singleWhere((c) => c.id == group.id).members.single,
      isA<Member>().having((m) => m.role, 'role', MemberRole.owner),
    );
    await expectLater(ravi.send(chat, 'hi'), failsWith(ErrorCode.forbidden));
  });
}
