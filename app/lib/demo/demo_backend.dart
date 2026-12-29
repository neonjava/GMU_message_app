import 'dart:async';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:gmu_server/gmu_server.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart' as shelf;
import 'package:stream_channel/stream_channel.dart';

import '../data/api_client.dart';
import '../data/backend.dart';
import 'demo_people.dart';
import 'demo_picture.dart';
import 'open_database.dart';

/// The real chat server, running inside the app with an in-memory database.
///
/// Demo mode is not a set of fake screens: every request goes through the same
/// server code as production. Only the network in between is missing.
class DemoBackend implements Backend {
  DemoBackend._(this._server);

  /// The visitor is called [guestName], or Hemanth without one.
  static Future<DemoBackend> start({
    String? guestName,
    Future<Uint8List> Function() drawPicture = drawDemoPicture,
  }) async {
    // Lets the seeded conversations happen earlier today and yesterday.
    var offset = Duration.zero;
    final server = GmuServer(
      database: await openDemoDatabase(),
      blobs: MemoryBlobStore(),
      // The demo passwords protect nothing, and a browser would need seconds
      // to hash them at full strength.
      hasher: PasswordHasher(memoryKiB: 64, iterations: 1),
      clock: () => DateTime.now().add(offset),
    );
    final backend = DemoBackend._(server);
    backend._people = await DemoPeople.arrive(
      backend,
      guestName: guestName,
      picture: await drawPicture(),
      setAge: (age) => offset = -age,
    );
    return backend;
  }

  final GmuServer _server;
  late final DemoPeople _people;

  /// The account the visitor uses.
  AuthSession get guest => _people.guest;

  @override
  final Uri address = Uri.parse('http://demo.localhost');

  @override
  late final http.Client client = _InAppClient(_server.handler);

  @override
  Future<StreamChannel<Object?>> connect() async {
    final pair = StreamChannelController<Object?>();
    _server.connect(pair.foreign);
    return pair.local;
  }

  ApiClient signedInAs(AuthSession session) =>
      ApiClient(this, token: session.token);

  @override
  Future<void> close() async {
    await _people.leave();
    await _server.close();
  }
}

/// Calls the server's request handler directly.
class _InAppClient extends http.BaseClient {
  _InAppClient(this._handler);

  final shelf.Handler _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _handler(
      shelf.Request(
        request.method,
        request.url,
        headers: request.headers,
        body: request.finalize(),
      ),
    );
    return http.StreamedResponse(
      response.read(),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}
