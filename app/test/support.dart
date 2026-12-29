import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/data/api_client.dart';
import 'package:gmu_message/data/backend.dart';
import 'package:gmu_message/data/chat_store.dart';
import 'package:gmu_message/data/local_store.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:gmu_server/gmu_server.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart' as shelf;
import 'package:sqlite3/sqlite3.dart';
import 'package:stream_channel/stream_channel.dart';

/// The real server without a network, plus a switch that cuts the connection.
class FakeNetwork implements Backend {
  final server = GmuServer(
    database: sqlite3.openInMemory(),
    blobs: MemoryBlobStore(),
    hasher: PasswordHasher(memoryKiB: 64, iterations: 1),
  );
  final _open = <StreamChannel<Object?>>{};
  var _isUp = true;

  /// Lets a request reach the server and then loses the reply.
  var loseNextReply = false;

  set isUp(bool value) {
    _isUp = value;
    if (value) return;
    for (final channel in _open.toList()) {
      unawaited(channel.sink.close());
    }
    _open.clear();
  }

  @override
  Uri get address => Uri.parse('http://test.localhost');

  @override
  late final http.Client client = _Client(this);

  @override
  Future<StreamChannel<Object?>> connect() async {
    if (!_isUp) throw http.ClientException('No network');
    final pair = StreamChannelController<Object?>();
    server.connect(pair.foreign);
    _open.add(pair.local);
    return pair.local;
  }

  Future<AuthSession> register(String username) => ApiClient(this).register(
    username: username,
    password: 'correct horse',
    displayName: username[0].toUpperCase() + username.substring(1),
    headline: 'Engineer',
    colour: 0,
  );

  ApiClient api(AuthSession session) => ApiClient(this, token: session.token);

  @override
  Future<void> close() => server.close();
}

class _Client extends http.BaseClient {
  _Client(this._network);

  final FakeNetwork _network;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_network._isUp) throw http.ClientException('No network');
    final response = await _network.server.handler(
      shelf.Request(
        request.method,
        request.url,
        headers: request.headers,
        body: request.finalize(),
      ),
    );
    if (_network.loseNextReply) {
      _network.loseNextReply = false;
      throw http.ClientException('Connection reset');
    }
    return http.StreamedResponse(
      response.read(),
      response.statusCode,
      headers: response.headers,
    );
  }
}

ChatStore openStore(
  FakeNetwork network,
  AuthSession session, {
  LocalStore? local,
  void Function()? onSignedOut,
}) {
  final store = ChatStore(
    api: network.api(session),
    meId: session.user.id,
    me: session.user,
    local: local ?? MemoryStore(),
    onSignedOut: onSignedOut ?? () {},
    firstRetry: const Duration(milliseconds: 10),
  );
  addTearDown(store.dispose);
  return store;
}

/// Waits until [condition] holds, checking after every change.
Future<void> until(ChatStore store, bool Function() condition) async {
  if (condition()) return;
  final done = Completer<void>();
  void check() {
    if (!done.isCompleted && condition()) done.complete();
  }

  store.addListener(check);
  try {
    await done.future.timeout(const Duration(seconds: 5));
  } finally {
    store.removeListener(check);
  }
}

Future<void> untilOnline(ChatStore store) =>
    until(store, () => store.status == ConnectionStatus.online);

final onePixelPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, 0x48, //
  0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 0x1F, 0x15, 0xC4, 0x89, 0,
  0, 0, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0xDA, 0x63, 0x64, 0x60, 0xF8, 0x5F,
  0x0F, 0, 0x02, 0x87, 0x01, 0x80, 0xEB, 0x47, 0xBA, 0x92, 0, 0, 0, 0, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);
