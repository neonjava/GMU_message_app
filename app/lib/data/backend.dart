import 'package:http/http.dart' as http;
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// How the app reaches a server. The rest of the app cannot tell whether it is
/// talking over the network or to the demo server inside the app.
abstract interface class Backend {
  Uri get address;
  http.Client get client;

  /// Opens a socket, or throws when the server cannot be reached.
  Future<StreamChannel<Object?>> connect();

  Future<void> close();
}

class NetworkBackend implements Backend {
  NetworkBackend(this.address);

  @override
  final Uri address;

  @override
  final http.Client client = http.Client();

  @override
  Future<StreamChannel<Object?>> connect() async {
    final channel = WebSocketChannel.connect(
      address.replace(
        scheme: address.scheme == 'https' ? 'wss' : 'ws',
        path: '/v1/ws',
      ),
    );
    await channel.ready.timeout(const Duration(seconds: 15));
    return channel;
  }

  @override
  Future<void> close() async => client.close();
}
