/// The parts of the server that need a real operating system.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_static/shelf_static.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:sqlite3/sqlite3.dart';

import 'gmu_server.dart';

class ServerConfig {
  const ServerConfig({
    this.port = 8080,
    this.dataDir = 'data',
    this.webRoot,
    this.trustProxy = false,
  });

  factory ServerConfig.fromEnvironment(Map<String, String> env) {
    final port = int.tryParse(env['PORT'] ?? '8080');
    if (port == null || port < 0 || port > 65535) {
      throw FormatException('PORT is not a valid port: ${env['PORT']}');
    }
    final webRoot = env['WEB_ROOT'] ?? '';
    return ServerConfig(
      port: port,
      dataDir: env['DATA_DIR'] ?? 'data',
      webRoot: webRoot.isEmpty ? null : webRoot,
      trustProxy: env['TRUST_PROXY'] == 'true',
    );
  }

  /// Zero picks any free port.
  final int port;
  final String dataDir;

  /// Folder with the built web app, served next to the API when set.
  final String? webRoot;

  /// Only turn this on behind a reverse proxy. Without one, anybody could
  /// send X-Forwarded-For and dodge the sign-in rate limit.
  final bool trustProxy;
}

class FileBlobStore implements BlobStore {
  FileBlobStore(this._directory) {
    _directory.createSync(recursive: true);
  }

  final Directory _directory;

  // Ids are made by the server from a URL-safe alphabet, so they cannot
  // contain a path.
  File _file(String id) => File('${_directory.path}/$id');

  @override
  Future<void> write(String id, Uint8List bytes) =>
      _file(id).writeAsBytes(bytes, flush: true);

  @override
  Future<Uint8List?> read(String id) async {
    final file = _file(id);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
  }
}

class RunningServer {
  RunningServer._(this._http, this._server);

  final HttpServer _http;
  final GmuServer _server;

  int get port => _http.port;

  Future<void> close() async {
    // Open sockets would otherwise keep the HTTP server from finishing.
    final stopped = _http.close();
    await _server.close();
    await stopped;
  }
}

Future<RunningServer> startServer(
  ServerConfig config, {
  void Function(String line) log = _toStderr,
}) async {
  Directory(config.dataDir).createSync(recursive: true);
  final database = sqlite3.open('${config.dataDir}/gmu.db')
    // Readers do not wait for the writer, and a crash cannot corrupt the file.
    ..execute('PRAGMA journal_mode = WAL')
    ..execute('PRAGMA synchronous = NORMAL')
    ..execute('PRAGMA busy_timeout = 5000');
  final server = GmuServer(
    database: database,
    blobs: FileBlobStore(Directory('${config.dataDir}/images')),
    // Hashing takes a noticeable fraction of a second on purpose. Doing it in
    // another isolate keeps messages moving in the meantime.
    hasher: PasswordHasher(runner: Isolate.run),
    clientAddress: (request) => _clientAddress(request, config.trustProxy),
    onError: (error, stack) => log('error: $error\n$stack'),
  );
  final socketHandler = webSocketHandler(
    (channel, _) => server.connect(channel),
    // Notices phones that vanished without closing the connection.
    pingInterval: const Duration(seconds: 25),
  );
  final webRoot = config.webRoot;
  final web = webRoot == null
      ? null
      : createStaticHandler(webRoot, defaultDocument: 'index.html');

  final handler = const Pipeline()
      .addMiddleware(_crossOrigin)
      .addMiddleware(_accessLog(log))
      .addHandler((request) {
        final path = request.url.path;
        if (path == 'v1/ws') return socketHandler(request);
        if (web == null || path.startsWith('v1/') || path == 'healthz') {
          return server.handler(request);
        }
        return web(request);
      });
  final http = await shelf_io.serve(
    handler,
    InternetAddress.anyIPv4,
    config.port,
  );
  return RunningServer._(http, server);
}

String _clientAddress(Request request, bool trustProxy) {
  final forwarded = request.headers['x-forwarded-for'];
  // A proxy appends the address it saw, so only the last entry is its word.
  if (trustProxy && forwarded != null) return forwarded.split(',').last.trim();
  final info = request.context['shelf.io.connection_info'];
  return info is HttpConnectionInfo ? info.remoteAddress.address : 'unknown';
}

/// Lets the web app be hosted somewhere else. That is safe because sign-in
/// uses a header and never a cookie, so another site has nothing to ride on.
Handler _crossOrigin(Handler inner) => (request) async {
  const headers = {
    'access-control-allow-origin': '*',
    'access-control-allow-headers': 'authorization, content-type',
    'access-control-allow-methods': 'GET, POST, PUT, DELETE',
    'access-control-max-age': '86400',
  };
  if (request.method == 'OPTIONS') return Response(204, headers: headers);
  final response = await inner(request);
  return response.change(headers: headers);
};

/// Logs the path without its query, which may hold what someone searched for.
Middleware _accessLog(void Function(String) log) =>
    (inner) => (request) async {
      final watch = Stopwatch()..start();
      final response = await inner(request);
      final path = request.url.path;
      if (path != 'healthz') {
        log(
          '${request.method} /$path ${response.statusCode} '
          '${watch.elapsedMilliseconds}ms',
        );
      }
      return response;
    };

void _toStderr(String line) =>
    stderr.writeln('${DateTime.now().toUtc().toIso8601String()} $line');
