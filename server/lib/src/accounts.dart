import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:sqlite3/common.dart' show Row;

import 'database.dart';
import 'hub.dart';
import 'ids.dart';
import 'password_hasher.dart';

DateTime? timeOf(Object? millis) => millis == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(millis as int, isUtc: true);

/// Sign up, sign in, profiles and blocking.
class Accounts {
  Accounts(this._db, this._hub, this._hasher, this._clock);

  final Database _db;
  final Hub _hub;
  final PasswordHasher _hasher;
  final DateTime Function() _clock;

  static const _sessionLife = Duration(days: 60);

  /// Compared against when a username does not exist, so that a wrong name
  /// takes as long as a wrong password and the two cannot be told apart.
  late final Future<String> _decoyHash = _hasher.hash('decoy');

  int get _now => _clock().millisecondsSinceEpoch;

  Future<AuthSession> register({
    required String username,
    required String password,
    required String displayName,
    required String department,
    required int colour,
  }) async {
    _check(Validate.username(username));
    _check(Validate.password(password));
    _check(Validate.displayName(displayName));
    _check(Validate.optional(department, Limits.departmentMax));
    final passwordHash = await _hasher.hash(password);
    final id = newId();
    final added = _db.execute(
      'INSERT OR IGNORE INTO users '
      '(id, username, display_name, department, colour, password_hash, '
      'created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        username,
        displayName.trim(),
        department.trim(),
        colour.clamp(0, Limits.colourCount - 1),
        passwordHash,
        _now,
      ],
    );
    if (added == 0) {
      throw const ApiError(ErrorCode.conflict, 'That username is taken');
    }
    return _startSession(id);
  }

  Future<AuthSession> login(String username, String password) async {
    // Checked before hashing: see Limits.passwordMax.
    if (password.length > Limits.passwordMax) throw _wrongLogin;
    final row = _db.selectOne(
      'SELECT id, password_hash FROM users '
      'WHERE username = ? AND deleted_at IS NULL',
      [username],
    );
    final stored = row?['password_hash'] as String? ?? await _decoyHash;
    final matches = await _hasher.verify(password, stored);
    if (row == null || !matches) throw _wrongLogin;
    return _startSession(row['id'] as String);
  }

  static const _wrongLogin = ApiError(
    ErrorCode.unauthenticated,
    'That username and password do not match',
  );

  AuthSession _startSession(String userId) {
    final token = newToken();
    _db.execute('DELETE FROM sessions WHERE expires_at < ?', [_now]);
    _db.execute('INSERT INTO sessions VALUES (?, ?, ?)', [
      hashToken(token),
      userId,
      _now + _sessionLife.inMilliseconds,
    ]);
    return AuthSession(token: token, user: user(userId));
  }

  SignedIn? authenticate(String token) {
    final sessionId = hashToken(token);
    final row = _db.selectOne(
      'SELECT user_id, expires_at FROM sessions WHERE token_hash = ?',
      [sessionId],
    );
    if (row == null) return null;
    final left = (row['expires_at'] as int) - _now;
    if (left <= 0) return null;
    // Keep active people signed in, writing at most once a day.
    if (left < (_sessionLife - const Duration(days: 1)).inMilliseconds) {
      _db.execute('UPDATE sessions SET expires_at = ? WHERE token_hash = ?', [
        _now + _sessionLife.inMilliseconds,
        sessionId,
      ]);
    }
    return (userId: row['user_id'] as String, sessionId: sessionId);
  }

  void logout(SignedIn session) {
    _db.execute('DELETE FROM sessions WHERE token_hash = ?', [
      session.sessionId,
    ]);
    _hub.disconnect(session.userId, sessionId: session.sessionId);
  }

  /// Also signs out every other device, since a leaked password is the usual
  /// reason to change it.
  Future<void> changePassword(
    SignedIn session,
    String current,
    String next,
  ) async {
    _check(Validate.password(next));
    await _confirmPassword(session.userId, current);
    final hash = await _hasher.hash(next);
    _db.transaction(() {
      _db.execute('UPDATE users SET password_hash = ? WHERE id = ?', [
        hash,
        session.userId,
      ]);
      _db.execute(
        'DELETE FROM sessions WHERE user_id = ? AND token_hash <> ?',
        [session.userId, session.sessionId],
      );
    });
    _hub.disconnect(session.userId, keep: session.sessionId);
  }

  Future<void> _confirmPassword(String userId, String password) async {
    final row = _db.selectOne('SELECT password_hash FROM users WHERE id = ?', [
      userId,
    ]);
    if (password.length > Limits.passwordMax ||
        !await _hasher.verify(password, row!['password_hash'] as String)) {
      throw const ApiError(
        ErrorCode.forbidden,
        'The current password is not right',
      );
    }
  }

  /// Removes everything personal. The row stays, because other people's
  /// conversations still point at it.
  Future<void> delete(
    SignedIn session,
    String password, {
    required void Function() leaveGroups,
  }) async {
    final id = session.userId;
    await _confirmPassword(id, password);
    _db.transaction(() {
      leaveGroups();
      _db.execute(
        'UPDATE users SET username = ?, display_name = ?, department = ?, '
        'about = ?, password_hash = ?, last_seen_at = NULL, deleted_at = ? '
        'WHERE id = ?',
        ['deleted:$id', 'Deleted account', '', '', '', _now, id],
      );
      _db.execute('DELETE FROM sessions WHERE user_id = ?', [id]);
      _db.execute('DELETE FROM blocks WHERE blocker_id = ? OR blocked_id = ?', [
        id,
        id,
      ]);
    });
    _hub
      ..sendAll(contactsOf(id), UserEvent(user(id)))
      ..disconnect(id);
  }

  User user(String id) {
    final row = _db.selectOne('SELECT * FROM users WHERE id = ?', [id]);
    if (row == null) {
      throw const ApiError(ErrorCode.notFound, 'No such person');
    }
    return _user(row);
  }

  List<User> users(Iterable<String> ids) => [for (final id in ids) user(id)];

  User _user(Row row) => User(
    id: row['id'] as String,
    username: row['deleted_at'] == null ? row['username'] as String : '',
    displayName: row['display_name'] as String,
    department: row['department'] as String,
    about: row['about'] as String,
    colour: row['colour'] as int,
    lastSeenAt: timeOf(row['last_seen_at']),
    isDeleted: row['deleted_at'] != null,
  );

  User update(
    String userId, {
    required String displayName,
    required String department,
    required String about,
    required int colour,
  }) {
    _check(Validate.displayName(displayName));
    _check(Validate.optional(department, Limits.departmentMax));
    _check(Validate.optional(about, Limits.aboutMax));
    _db.execute(
      'UPDATE users SET display_name = ?, department = ?, about = ?, '
      'colour = ? WHERE id = ?',
      [
        displayName.trim(),
        department.trim(),
        about.trim(),
        colour.clamp(0, Limits.colourCount - 1),
        userId,
      ],
    );
    final updated = user(userId);
    _hub.sendAll({userId, ...contactsOf(userId)}, UserEvent(updated));
    return updated;
  }

  List<User> search(String userId, String query) {
    final text = query.trim();
    if (text.length < 2) return const [];
    final pattern = likePattern(text);
    return [
      for (final row in _db.select(
        r'''
SELECT * FROM users
WHERE id <> ?1 AND deleted_at IS NULL
  AND (username LIKE ?2 ESCAPE '\' OR display_name LIKE ?2 ESCAPE '\'
       OR department LIKE ?2 ESCAPE '\')
  AND id NOT IN (SELECT blocker_id FROM blocks WHERE blocked_id = ?1)
ORDER BY display_name COLLATE NOCASE LIMIT 30''',
        [userId, pattern],
      ))
        _user(row),
    ];
  }

  void setBlocked(String userId, String otherId, {required bool blocked}) {
    if (userId == otherId) {
      throw const ApiError(ErrorCode.invalid, 'You cannot block yourself');
    }
    user(otherId);
    _db.execute(
      blocked
          ? 'INSERT OR IGNORE INTO blocks VALUES (?, ?)'
          : 'DELETE FROM blocks WHERE blocker_id = ? AND blocked_id = ?',
      [userId, otherId],
    );
    // Neither side should keep seeing when the other is around.
    final visible = !isBlockedBetween(userId, otherId);
    for (final (viewer, subject) in [(userId, otherId), (otherId, userId)]) {
      _hub.send(
        viewer,
        PresenceEvent(
          userId: subject,
          isOnline: visible && _hub.isOnline(subject),
        ),
      );
    }
  }

  List<String> blockedIds(String userId) => [
    for (final row in _db.select(
      'SELECT blocked_id FROM blocks WHERE blocker_id = ?',
      [userId],
    ))
      row['blocked_id'] as String,
  ];

  bool isBlockedBetween(String a, String b) =>
      _db.selectOne(
        'SELECT 1 FROM blocks WHERE (blocker_id = ?1 AND blocked_id = ?2) '
        'OR (blocker_id = ?2 AND blocked_id = ?1)',
        [a, b],
      ) !=
      null;

  /// People who may see this user's presence: anyone sharing a conversation,
  /// minus blocks in either direction.
  List<String> contactsOf(String userId) => [
    for (final row in _db.select(
      '''
SELECT DISTINCT other.user_id FROM members AS mine
JOIN members AS other ON other.conversation_id = mine.conversation_id
WHERE mine.user_id = ?1 AND other.user_id <> ?1
  AND other.user_id NOT IN (
    SELECT blocked_id FROM blocks WHERE blocker_id = ?1
    UNION SELECT blocker_id FROM blocks WHERE blocked_id = ?1)''',
      [userId],
    ))
      row['user_id'] as String,
  ];

  void presenceChanged(String userId, {required bool isOnline}) {
    final now = _clock();
    if (!isOnline) {
      // A deleted account must not get a "last seen" back.
      _db.execute(
        'UPDATE users SET last_seen_at = ? '
        'WHERE id = ? AND deleted_at IS NULL',
        [now.millisecondsSinceEpoch, userId],
      );
    }
    _hub.sendAll(
      contactsOf(userId),
      PresenceEvent(
        userId: userId,
        isOnline: isOnline,
        lastSeenAt: isOnline ? null : now,
      ),
    );
  }
}

/// Turns a validation message into an error the app can show.
void _check(String? problem) {
  if (problem != null) throw ApiError(ErrorCode.invalid, problem);
}

/// Matches [text] anywhere, treating % and _ as ordinary characters.
String likePattern(String text) =>
    '%${text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}')}%';
