import 'dart:async';
import 'dart:convert';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:stream_channel/stream_channel.dart';

typedef SignedIn = ({String userId, String sessionId});

/// Every open WebSocket, grouped by user. One person can be connected from a
/// phone and a laptop at once.
class Hub {
  /// Set by the server once the services that need the hub exist.
  late SignedIn? Function(String token) authenticate;
  late void Function(String userId, String conversationId) onTyping;
  late void Function(String userId, String conversationId, int seq) onDelivered;
  late void Function(String userId, {required bool isOnline}) onPresence;
  late List<String> Function(String userId) contactsOf;

  static const _authTimeout = Duration(seconds: 10);

  /// Every legitimate frame is tiny.
  static const _maxFrame = 2048;

  final _connections = <String, Set<_Connection>>{};

  bool isOnline(String userId) => _connections.containsKey(userId);

  void send(String userId, ServerEvent event) {
    final connections = _connections[userId];
    if (connections == null) return;
    final frame = jsonEncode(event.toJson());
    for (final connection in connections) {
      connection.sink.add(frame);
    }
  }

  void sendAll(Iterable<String> userIds, ServerEvent event) {
    for (final userId in userIds) {
      send(userId, event);
    }
  }

  /// Closes the sockets of one session, or of every session but [keep].
  void disconnect(String userId, {String? sessionId, String? keep}) {
    for (final connection in [...?_connections[userId]]) {
      final matches = sessionId == null
          ? connection.sessionId != keep
          : connection.sessionId == sessionId;
      if (matches) unawaited(connection.sink.close());
    }
  }

  /// Takes over a new socket. The token arrives in the first frame and not in
  /// the URL, because URLs end up in proxy logs.
  void attach(StreamChannel<Object?> channel) {
    _Connection? connection;
    final timeout = Timer(_authTimeout, () => channel.sink.close());

    void receive(Object? raw) {
      if (raw is! String || raw.length > _maxFrame) {
        unawaited(channel.sink.close());
        return;
      }
      final frame = jsonDecode(raw) as Json;
      final current = connection;
      if (current == null) {
        final session = frame['type'] == 'auth'
            ? authenticate(frame.read('token'))
            : null;
        timeout.cancel();
        if (session == null) {
          unawaited(channel.sink.close());
          return;
        }
        connection = _open(session, channel.sink);
        return;
      }
      switch (frame['type']) {
        case 'typing':
          if (current.mayType()) {
            onTyping(current.userId, frame.read('conversationId'));
          }
        case 'delivered':
          onDelivered(
            current.userId,
            frame.read('conversationId'),
            frame.read('seq'),
          );
      }
    }

    channel.stream.listen(
      (raw) {
        try {
          receive(raw);
        } on ApiError {
          // For example "typing" sent just as the person was removed from the
          // group. Nothing is wrong with the socket.
        } on Object {
          // One bad frame ends that socket and nothing else.
          unawaited(channel.sink.close());
        }
      },
      onError: (_) {},
      onDone: () {
        timeout.cancel();
        if (connection case final open?) _close(open);
      },
    );
  }

  _Connection _open(SignedIn session, StreamSink<Object?> sink) {
    final userId = session.userId;
    final connection = _Connection(userId, session.sessionId, sink);
    final isFirst = !isOnline(userId);
    (_connections[userId] ??= {}).add(connection);
    final online = contactsOf(userId).where(isOnline).toList();
    sink.add(jsonEncode(ReadyEvent(onlineIds: online).toJson()));
    if (isFirst) onPresence(userId, isOnline: true);
    return connection;
  }

  void _close(_Connection connection) {
    final open = _connections[connection.userId];
    if (open == null || !open.remove(connection) || open.isNotEmpty) return;
    _connections.remove(connection.userId);
    onPresence(connection.userId, isOnline: false);
  }

  Future<void> close() async {
    for (final connections in [..._connections.values]) {
      for (final connection in [...connections]) {
        await connection.sink.close();
      }
    }
  }
}

class _Connection {
  _Connection(this.userId, this.sessionId, this.sink);

  final String userId;
  final String sessionId;
  final StreamSink<Object?> sink;
  final _sinceTyping = Stopwatch();

  /// The app sends "typing" every few seconds. Faster than that is noise that
  /// would be multiplied by every member of a group.
  bool mayType() {
    if (_sinceTyping.isRunning && _sinceTyping.elapsedMilliseconds < 1000) {
      return false;
    }
    _sinceTyping
      ..reset()
      ..start();
    return true;
  }
}
