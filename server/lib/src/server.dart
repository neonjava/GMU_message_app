import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:stream_channel/stream_channel.dart';

import 'accounts.dart';
import 'blob_store.dart';
import 'chats.dart';
import 'database.dart';
import 'hub.dart';
import 'password_hasher.dart';
import 'rate_limiter.dart';

/// Wires the parts together and exposes them over HTTP and sockets.
class GmuServer {
  GmuServer({
    required CommonDatabase database,
    required BlobStore blobs,
    PasswordHasher? hasher,
    DateTime Function()? clock,
    String Function(Request)? clientAddress,
    void Function(Object error, StackTrace stack)? onError,
  }) : _db = Database(database),
       _clientAddress = clientAddress ?? ((_) => 'local'),
       _onError = onError ?? ((_, _) {}) {
    final now = clock ?? DateTime.now;
    _accounts = Accounts(_db, _hub, hasher ?? PasswordHasher(), now);
    _chats = Chats(_db, _hub, _accounts, blobs, now);
    _hub
      ..authenticate = _accounts.authenticate
      ..contactsOf = _accounts.contactsOf
      ..onPresence = _accounts.presenceChanged
      ..onTyping = _chats.typing
      ..onDelivered = _chats.markDelivered;
    // Guessing passwords is the attack to slow down: 10 tries, then 5 a minute.
    _authLimit = RateLimiter(burst: 10, perMinute: 5, clock: now);
    _writeLimit = RateLimiter(burst: 60, perMinute: 120, clock: now);
    _uploadLimit = RateLimiter(burst: 10, perMinute: 10, clock: now);
    _chats.deleteAbandonedUploads();
  }

  final Database _db;
  final String Function(Request) _clientAddress;
  final void Function(Object, StackTrace) _onError;
  final _hub = Hub();
  late final Accounts _accounts;
  late final Chats _chats;
  late final RateLimiter _authLimit;
  late final RateLimiter _writeLimit;
  late final RateLimiter _uploadLimit;

  /// Every JSON body the app sends is far below this.
  static const _maxJsonBytes = 64 * 1024;

  late final Handler handler = const Pipeline()
      .addMiddleware(_errors)
      .addHandler(_routes().call);

  /// Hands a new WebSocket to the server.
  void connect(StreamChannel<Object?> channel) => _hub.attach(channel);

  Future<void> close() async {
    await _hub.close();
    _db.close();
  }

  Router _routes() {
    final router = Router(
      notFoundHandler: (_) =>
          _error(const ApiError(ErrorCode.notFound, 'No such address')),
    );

    router.get('/healthz', (Request _) {
      _db.currentRev; // Proves the database answers.
      return _json({'status': 'ok'});
    });

    // Accounts
    router.post('/v1/auth/register', (Request request) async {
      _limit(_authLimit, _clientAddress(request));
      final body = await _body(request);
      return _json(
        await _accounts.register(
          username: body.read('username'),
          password: body.read('password'),
          displayName: body.read('displayName'),
          department: body.read('department'),
          colour: body.read('colour'),
        ),
      );
    });
    router.post('/v1/auth/login', (Request request) async {
      _limit(_authLimit, _clientAddress(request));
      final body = await _body(request);
      return _json(
        await _accounts.login(body.read('username'), body.read('password')),
      );
    });
    router.post(
      '/v1/auth/logout',
      _signedIn((request, me) {
        _accounts.logout(me);
        return _done;
      }),
    );
    router.put(
      '/v1/me',
      _write((request, me) async {
        final body = await _body(request);
        return _json(
          _accounts.update(
            me.userId,
            displayName: body.read('displayName'),
            department: body.read('department'),
            about: body.read('about'),
            colour: body.read('colour'),
          ),
        );
      }),
    );
    router.post(
      '/v1/me/password',
      _signedIn((request, me) async {
        _limit(_authLimit, me.userId);
        final body = await _body(request);
        await _accounts.changePassword(
          me,
          body.read('current'),
          body.read('next'),
        );
        return _done;
      }),
    );
    router.post(
      '/v1/me/delete',
      _signedIn((request, me) async {
        _limit(_authLimit, me.userId);
        final body = await _body(request);
        await _accounts.delete(
          me,
          body.read('password'),
          leaveGroups: () => _chats.leaveAllGroups(me.userId),
        );
        return _done;
      }),
    );

    // People
    router.get(
      '/v1/users',
      _signedIn(
        (request, me) => _json(_accounts.search(me.userId, _query(request))),
      ),
    );
    router.put(
      '/v1/users/<id>/block',
      _write((request, me) async {
        final body = await _body(request);
        _accounts.setBlocked(
          me.userId,
          request.params['id']!,
          blocked: body.read('blocked'),
        );
        return _done;
      }),
    );

    // Conversations
    router.get(
      '/v1/sync',
      _signedIn(
        (request, me) =>
            _json(_chats.sync(me.userId, _number(request, 'since') ?? 0)),
      ),
    );
    router.get(
      '/v1/search',
      _signedIn(
        (request, me) => _json(_chats.search(me.userId, _query(request))),
      ),
    );
    router.get(
      '/v1/open-groups',
      _signedIn(
        (request, me) => _json(_chats.openGroups(me.userId, _query(request))),
      ),
    );
    router.post(
      '/v1/conversations/direct',
      _write((request, me) async {
        final body = await _body(request);
        return _json(_chats.openDirect(me.userId, body.read('userId')));
      }),
    );
    router.post(
      '/v1/conversations/group',
      _write((request, me) async {
        final body = await _body(request);
        return _json(
          _chats.createGroup(
            me.userId,
            title: body.read('title'),
            topic: body.read('topic'),
            isOpen: body.read('isOpen'),
            memberIds: _ids(body),
          ),
        );
      }),
    );
    router.put(
      '/v1/conversations/<id>',
      _write((request, me) async {
        final body = await _body(request);
        _chats.updateGroup(
          me.userId,
          request.params['id']!,
          title: body.read('title'),
          topic: body.read('topic'),
          isOpen: body.read('isOpen'),
        );
        return _done;
      }),
    );
    router.post(
      '/v1/conversations/<id>/join',
      _write(
        (request, me) => _json(_chats.join(me.userId, request.params['id']!)),
      ),
    );
    router.post(
      '/v1/conversations/<id>/leave',
      _write((request, me) {
        _chats.leave(me.userId, request.params['id']!);
        return _done;
      }),
    );
    router.post(
      '/v1/conversations/<id>/members',
      _write((request, me) async {
        final body = await _body(request);
        _chats.addMembers(me.userId, request.params['id']!, _ids(body));
        return _done;
      }),
    );
    router.put(
      '/v1/conversations/<id>/members/<userId>',
      _write((request, me) async {
        final body = await _body(request);
        final role = MemberRole.values.asNameMap()[body['role']];
        if (role == null) throw const FormatException('Unknown role');
        _chats.setRole(
          me.userId,
          request.params['id']!,
          request.params['userId']!,
          role,
        );
        return _done;
      }),
    );
    router.delete(
      '/v1/conversations/<id>/members/<userId>',
      _write((request, me) {
        _chats.removeMember(
          me.userId,
          request.params['id']!,
          request.params['userId']!,
        );
        return _done;
      }),
    );
    router.post(
      '/v1/conversations/<id>/read',
      _signedIn((request, me) async {
        final body = await _body(request);
        _chats.markRead(me.userId, request.params['id']!, body.read('seq'));
        return _done;
      }),
    );

    // Messages
    router.get(
      '/v1/conversations/<id>/messages',
      _signedIn(
        (request, me) => _json(
          _chats.history(
            me.userId,
            request.params['id']!,
            before: _number(request, 'before'),
            limit: _number(request, 'limit') ?? Limits.pageSize,
          ),
        ),
      ),
    );
    router.post(
      '/v1/conversations/<id>/messages',
      _write((request, me) async {
        final body = await _body(request);
        return _json(
          _chats.send(
            me.userId,
            request.params['id']!,
            id: body.read('id'),
            text: body.read('text'),
            replyToId: body.read('replyToId'),
            attachmentId: body.read('attachmentId'),
          ),
        );
      }),
    );
    router.put(
      '/v1/messages/<id>',
      _write((request, me) async {
        final body = await _body(request);
        return _json(
          _chats.edit(me.userId, request.params['id']!, body.read('text')),
        );
      }),
    );
    router.delete(
      '/v1/messages/<id>',
      _write(
        (request, me) => _json(_chats.delete(me.userId, request.params['id']!)),
      ),
    );
    router.put(
      '/v1/messages/<id>/reaction',
      _write((request, me) async {
        final body = await _body(request);
        return _json(
          _chats.react(me.userId, request.params['id']!, body.read('emoji')),
        );
      }),
    );

    // Images
    router.post(
      '/v1/attachments',
      _signedIn((request, me) async {
        _limit(_uploadLimit, me.userId);
        final bytes = await _read(request, Limits.attachmentBytesMax);
        return _json(await _chats.upload(me.userId, bytes));
      }),
    );
    router.get(
      '/v1/attachments/<id>',
      _signedIn((request, me) async {
        final file = await _chats.download(me.userId, request.params['id']!);
        return Response.ok(
          file.bytes,
          headers: {
            'content-type': file.mimeType,
            // The bytes behind an id never change.
            'cache-control': 'private, max-age=31536000, immutable',
            'x-content-type-options': 'nosniff',
          },
        );
      }),
    );
    return router;
  }

  // Request helpers ----------------------------------------------------------

  Handler _signedIn(FutureOr<Response> Function(Request, SignedIn) inner) =>
      (request) {
        final header = request.headers['authorization'] ?? '';
        final session = header.startsWith('Bearer ')
            ? _accounts.authenticate(header.substring(7))
            : null;
        if (session == null) {
          throw const ApiError(ErrorCode.unauthenticated, 'Sign in again');
        }
        return inner(request, session);
      };

  /// Like [_signedIn], for requests that change something.
  Handler _write(FutureOr<Response> Function(Request, SignedIn) inner) =>
      _signedIn((request, me) {
        _limit(_writeLimit, me.userId);
        return inner(request, me);
      });

  static void _limit(RateLimiter limiter, String key) {
    if (!limiter.allow(key)) {
      throw const ApiError(
        ErrorCode.rateLimited,
        'Too many tries. Wait a minute and try again',
      );
    }
  }

  /// Reads a body without ever holding more than [maxBytes] of it.
  ///
  /// Hanging up in the middle of an upload would show the sender a network
  /// error, so a body that is somewhat too big is read to its end, discarded,
  /// and answered properly. Far beyond the limit it is simply cut off.
  static Future<Uint8List> _read(Request request, int maxBytes) async {
    final builder = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in request.read()) {
      received += chunk.length;
      if (received <= maxBytes) {
        builder.add(chunk);
      } else {
        builder.clear();
        if (received > maxBytes * 8) break;
      }
    }
    if (received > maxBytes) {
      throw ApiError(
        ErrorCode.tooLarge,
        'That is too big. The limit is ${maxBytes ~/ 1024} KB',
      );
    }
    return builder.takeBytes();
  }

  static Future<Json> _body(Request request) async {
    final decoded = jsonDecode(
      utf8.decode(await _read(request, _maxJsonBytes)),
    );
    if (decoded is! Json) throw const FormatException('Expected an object');
    return decoded;
  }

  static Set<String> _ids(Json body) =>
      body.read<List<Object?>>('userIds').whereType<String>().toSet();

  static String _query(Request request) =>
      request.url.queryParameters['q'] ?? '';

  static int? _number(Request request, String name) =>
      int.tryParse(request.url.queryParameters[name] ?? '');

  // Response helpers ---------------------------------------------------------

  static Response get _done => _json(const <String, Object?>{});

  static Response _json(Object? body, {int status = 200}) => Response(
    status,
    body: jsonEncode(body),
    headers: const {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  );

  static Response _error(ApiError error) =>
      _json(error, status: error.code.status);

  Handler _errors(Handler inner) => (request) async {
    try {
      return await inner(request);
    } on ApiError catch (error) {
      return _error(error);
    } on FormatException {
      return _error(
        const ApiError(ErrorCode.invalid, 'That request is not valid'),
      );
    } catch (error, stack) {
      // The details are for the log. The caller only learns that it failed.
      _onError(error, stack);
      return _error(
        const ApiError(ErrorCode.internal, 'Something went wrong. Try again'),
      );
    }
  };
}
