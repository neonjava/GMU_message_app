import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:http/http.dart' as http;

import 'backend.dart';

/// The server could not be reached. Trying again later may work, unlike an
/// [ApiError], which is an answer.
class Unreachable implements Exception {
  const Unreachable();

  @override
  String toString() => 'Could not reach the server. Check your connection';
}

/// Text for any error a request can end in.
String describeError(Object error) => switch (error) {
  ApiError(:final message) => message,
  Unreachable() => '$error',
  _ => 'Something went wrong. Try again',
};

/// One method per request the server understands.
class ApiClient {
  ApiClient(this.backend, {this.token});

  final Backend backend;
  String? token;

  static const _timeout = Duration(seconds: 20);
  static const _uploadTimeout = Duration(minutes: 2);

  // Accounts
  Future<AuthSession> register({
    required String username,
    required String password,
    required String displayName,
    required String headline,
    required int colour,
  }) async => AuthSession.fromJson(
    await _json('POST', '/v1/auth/register', {
      'username': username,
      'password': password,
      'displayName': displayName,
      'headline': headline,
      'colour': colour,
    }),
  );

  Future<AuthSession> login(String username, String password) async =>
      AuthSession.fromJson(
        await _json('POST', '/v1/auth/login', {
          'username': username,
          'password': password,
        }),
      );

  Future<void> logout() => _json('POST', '/v1/auth/logout');

  Future<User> updateProfile({
    required String displayName,
    required String headline,
    required String about,
    required int colour,
  }) async => User.fromJson(
    await _json('PUT', '/v1/me', {
      'displayName': displayName,
      'headline': headline,
      'about': about,
      'colour': colour,
    }),
  );

  Future<void> changePassword(String current, String next) =>
      _json('POST', '/v1/me/password', {'current': current, 'next': next});

  Future<void> deleteAccount(String password) =>
      _json('POST', '/v1/me/delete', {'password': password});

  // People
  Future<List<User>> searchUsers(String query) =>
      _list('/v1/users', {'q': query}, User.fromJson);

  Future<void> setBlocked(String userId, {required bool blocked}) =>
      _json('PUT', '/v1/users/$userId/block', {'blocked': blocked});

  // Conversations
  Future<SyncPage> sync(int since) async => SyncPage.fromJson(
    await _json('GET', '/v1/sync', null, {'since': '$since'}),
  );

  Future<Conversation> openDirect(String userId) async => Conversation.fromJson(
    await _json('POST', '/v1/conversations/direct', {'userId': userId}),
  );

  Future<Conversation> createGroup({
    required String title,
    required String topic,
    required bool isOpen,
    required List<String> userIds,
  }) async => Conversation.fromJson(
    await _json('POST', '/v1/conversations/group', {
      'title': title,
      'topic': topic,
      'isOpen': isOpen,
      'userIds': userIds,
    }),
  );

  Future<void> updateGroup(
    String id, {
    required String title,
    required String topic,
    required bool isOpen,
  }) => _json('PUT', '/v1/conversations/$id', {
    'title': title,
    'topic': topic,
    'isOpen': isOpen,
  });

  Future<List<OpenGroup>> openGroups(String query) =>
      _list('/v1/open-groups', {'q': query}, OpenGroup.fromJson);

  Future<Conversation> join(String id) async =>
      Conversation.fromJson(await _json('POST', '/v1/conversations/$id/join'));

  Future<void> leave(String id) => _json('POST', '/v1/conversations/$id/leave');

  Future<void> addMembers(String id, List<String> userIds) =>
      _json('POST', '/v1/conversations/$id/members', {'userIds': userIds});

  Future<void> removeMember(String id, String userId) =>
      _json('DELETE', '/v1/conversations/$id/members/$userId');

  Future<void> setRole(String id, String userId, MemberRole role) => _json(
    'PUT',
    '/v1/conversations/$id/members/$userId',
    {'role': role.name},
  );

  Future<void> markRead(String id, int seq) =>
      _json('POST', '/v1/conversations/$id/read', {'seq': seq});

  // Messages
  Future<MessagePage> history(String id, {int? before}) async =>
      MessagePage.fromJson(
        await _json('GET', '/v1/conversations/$id/messages', null, {
          if (before != null) 'before': '$before',
        }),
      );

  Future<Message> send(
    String conversationId, {
    required String id,
    required String text,
    String? replyToId,
    String? attachmentId,
  }) async => Message.fromJson(
    await _json('POST', '/v1/conversations/$conversationId/messages', {
      'id': id,
      'text': text,
      'replyToId': replyToId,
      'attachmentId': attachmentId,
    }),
  );

  Future<Message> editMessage(String id, String text) async =>
      Message.fromJson(await _json('PUT', '/v1/messages/$id', {'text': text}));

  Future<Message> deleteMessage(String id) async =>
      Message.fromJson(await _json('DELETE', '/v1/messages/$id'));

  Future<Message> react(String id, String? emoji) async => Message.fromJson(
    await _json('PUT', '/v1/messages/$id/reaction', {'emoji': emoji}),
  );

  Future<List<Message>> searchMessages(String query) =>
      _list('/v1/search', {'q': query}, Message.fromJson);

  // Images
  Future<Attachment> upload(Uint8List bytes) async {
    final response = await _send(
      'POST',
      '/v1/attachments',
      bytes: bytes,
      timeout: _uploadTimeout,
    );
    return Attachment.fromJson(jsonDecode(response.body) as Json);
  }

  Future<Uint8List> download(String attachmentId) async =>
      (await _send('GET', '/v1/attachments/$attachmentId')).bodyBytes;

  // Plumbing
  Future<Json> _json(
    String method,
    String path, [
    Json? body,
    Map<String, String>? query,
  ]) async {
    final response = await _send(method, path, body: body, query: query);
    return jsonDecode(utf8.decode(response.bodyBytes)) as Json;
  }

  Future<List<T>> _list<T>(
    String path,
    Map<String, String> query,
    T Function(Json) convert,
  ) async {
    final response = await _send('GET', path, query: query);
    final items = jsonDecode(utf8.decode(response.bodyBytes)) as List<Object?>;
    return [for (final item in items) convert(item! as Json)];
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Json? body,
    Uint8List? bytes,
    Map<String, String>? query,
    Duration timeout = _timeout,
  }) async {
    final request = http.Request(
      method,
      backend.address.replace(path: path, queryParameters: query),
    );
    if (token case final token?) {
      request.headers['authorization'] = 'Bearer $token';
    }
    if (bytes != null) {
      request.headers['content-type'] = 'application/octet-stream';
      request.bodyBytes = bytes;
    } else if (body != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      final streamed = await backend.client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on Exception {
      // Every platform has its own socket, TLS and timeout exceptions. They
      // all mean the same thing here.
      throw const Unreachable();
    }
    if (response.statusCode == 200) return response;
    try {
      throw ApiError.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Json,
      );
    } on FormatException {
      // A proxy error page or a captive Wi-Fi login, not our server.
      throw const Unreachable();
    }
  }
}
