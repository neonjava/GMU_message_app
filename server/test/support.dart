import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:gmu_server/io.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

var _nextId = 0;

String freshId() => 'test-message-${(_nextId++).toString().padLeft(6, '0')}';

/// A real server on a free port, with its data in a temporary folder.
class TestServer {
  TestServer._(this._server, this._dir, this.logs);

  static Future<TestServer> start() async {
    final dir = await Directory.systemTemp.createTemp('gmu_server_test');
    final logs = <String>[];
    final server = await startServer(
      ServerConfig(port: 0, dataDir: dir.path),
      log: logs.add,
    );
    final result = TestServer._(server, dir, logs);
    addTearDown(result.stop);
    return result;
  }

  RunningServer _server;
  final Directory _dir;
  final List<String> logs;
  var _users = 0;

  Uri uri(String path) => Uri.parse('http://127.0.0.1:${_server.port}$path');

  Directory get images => Directory('${_dir.path}/images');

  Future<void> restart() async {
    await _server.close();
    _server = await startServer(
      ServerConfig(port: 0, dataDir: _dir.path),
      log: logs.add,
    );
  }

  Future<void> stop() async {
    await _server.close();
    await _dir.delete(recursive: true);
  }

  Future<TestUser> user(String username) async {
    // Nine sign-ups fit in the burst the rate limiter allows.
    expect(++_users, lessThan(10), reason: 'would hit the sign-up limit');
    final session = AuthSession.fromJson(
      await TestUser.anonymous(this).post('/v1/auth/register', {
        'username': username,
        'password': 'correct horse',
        'displayName': username[0].toUpperCase() + username.substring(1),
        'headline': 'Engineer',
        'colour': 1,
      }),
    );
    return TestUser(this, session.token, session.user);
  }
}

class TestUser {
  TestUser(this._server, this.token, this.user);

  TestUser.anonymous(TestServer server)
    : this(server, '', const User(id: '', username: '', displayName: ''));

  final TestServer _server;
  final String token;
  final User user;

  String get id => user.id;

  Future<http.Response> raw(String method, String path, [Object? body]) async {
    final request = http.Request(method, _server.uri(path))
      ..headers['authorization'] = 'Bearer $token';
    if (body is Uint8List) {
      request.bodyBytes = body;
    } else if (body != null) {
      request.body = jsonEncode(body);
    }
    return http.Response.fromStream(await request.send());
  }

  Future<T> _call<T>(String method, String path, [Object? body]) async {
    final response = await raw(method, path, body);
    final decoded = jsonDecode(response.body);
    if (response.statusCode != 200) throw ApiError.fromJson(decoded as Json);
    return decoded as T;
  }

  Future<Json> get(String path) => _call('GET', path);
  Future<List<Object?>> list(String path) => _call('GET', path);
  Future<Json> post(String path, [Object? body = const <String, Object?>{}]) =>
      _call('POST', path, body);
  Future<Json> put(String path, Object? body) => _call('PUT', path, body);
  Future<Json> delete(String path) => _call('DELETE', path);

  Future<SyncPage> sync([int since = 0]) async =>
      SyncPage.fromJson(await get('/v1/sync?since=$since'));

  Future<Conversation> direct(TestUser other) async => Conversation.fromJson(
    await post('/v1/conversations/direct', {'userId': other.id}),
  );

  Future<Conversation> group(
    String title, {
    List<TestUser> members = const [],
    bool isOpen = false,
  }) async => Conversation.fromJson(
    await post('/v1/conversations/group', {
      'title': title,
      'topic': '',
      'isOpen': isOpen,
      'userIds': [for (final member in members) member.id],
    }),
  );

  Future<Message> send(
    Conversation to,
    String text, {
    String? id,
    String? replyToId,
    String? attachmentId,
  }) async => Message.fromJson(
    await post('/v1/conversations/${to.id}/messages', {
      'id': id ?? freshId(),
      'text': text,
      'replyToId': replyToId,
      'attachmentId': attachmentId,
    }),
  );

  Future<MessagePage> history(Conversation of, [String query = '']) async =>
      MessagePage.fromJson(
        await get('/v1/conversations/${of.id}/messages$query'),
      );

  Future<TestSocket> connect() async {
    final socket = TestSocket(
      WebSocketChannel.connect(_server.uri('/v1/ws').replace(scheme: 'ws')),
    )..add(ClientFrame.auth(token));
    await socket.next<ReadyEvent>();
    return socket;
  }
}

class TestSocket {
  TestSocket(this._channel) {
    _channel.stream.listen((raw) {
      events.add(ServerEvent.fromJson(jsonDecode(raw as String) as Json));
      _changed.add(null);
    }, onDone: _closed.complete);
    addTearDown(close);
  }

  final WebSocketChannel _channel;
  final events = <ServerEvent>[];
  final _changed = StreamController<void>.broadcast();
  final _closed = Completer<void>();

  Future<void> get closed => _closed.future.timeout(const Duration(seconds: 5));

  void add(Json frame) => _channel.sink.add(jsonEncode(frame));

  /// Waits for the next event of type [T] and removes it from [events].
  Future<T> next<T extends ServerEvent>() async {
    while (true) {
      final found = events.whereType<T>().firstOrNull;
      if (found != null) {
        events.remove(found);
        return found;
      }
      await _changed.stream.first.timeout(
        const Duration(seconds: 5),
        onTimeout: () => fail('No $T arrived. Got: $events'),
      );
    }
  }

  Future<void> close() async {
    await _channel.sink.close();
  }
}

Matcher failsWith(ErrorCode code) =>
    throwsA(isA<ApiError>().having((error) => error.code, 'code', code));
