import 'package:sqlite3/common.dart';

/// Thin wrapper over SQLite: schema upgrades, transactions and the change
/// counter that sync is built on.
class Database {
  Database(this._db) {
    _db.execute('PRAGMA foreign_keys = ON');
    final version = _db.userVersion;
    for (var i = version; i < _migrations.length; i++) {
      transaction(() {
        _db.execute(_migrations[i]);
        _db.userVersion = i + 1;
      });
    }
  }

  final CommonDatabase _db;
  var _depth = 0;

  List<Row> select(String sql, [List<Object?> args = const []]) =>
      _db.select(sql, args);

  Row? selectOne(String sql, [List<Object?> args = const []]) =>
      _db.select(sql, args).firstOrNull;

  /// Returns how many rows changed.
  int execute(String sql, [List<Object?> args = const []]) {
    _db.execute(sql, args);
    return _db.updatedRows;
  }

  /// Runs [body] so that all of its writes happen or none do. Nested calls
  /// join the outer transaction.
  T transaction<T>(T Function() body) {
    if (_depth > 0) return body();
    _db.execute('BEGIN IMMEDIATE');
    _depth++;
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    } finally {
      _depth--;
    }
  }

  int get currentRev => selectOne('SELECT rev FROM counter')!['rev'] as int;

  int nextRev() =>
      selectOne('UPDATE counter SET rev = rev + 1 RETURNING rev')!['rev']
          as int;

  void close() => _db.close();
}

/// Applied in order, once each. Never edit an entry that has shipped: add a
/// new one after it.
const _migrations = [
  '''
-- Starts at 1, because a device asking for changes since 0 has never synced.
CREATE TABLE counter (rev INTEGER NOT NULL);
INSERT INTO counter VALUES (1);

CREATE TABLE users (
  id            TEXT PRIMARY KEY,
  username      TEXT NOT NULL UNIQUE,
  display_name  TEXT NOT NULL,
  headline    TEXT NOT NULL DEFAULT '',
  about         TEXT NOT NULL DEFAULT '',
  colour        INTEGER NOT NULL DEFAULT 0,
  password_hash TEXT NOT NULL,
  created_at    INTEGER NOT NULL,
  last_seen_at  INTEGER,
  deleted_at    INTEGER
);

CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);
CREATE INDEX sessions_user ON sessions(user_id);

CREATE TABLE conversations (
  id         TEXT PRIMARY KEY,
  kind       TEXT NOT NULL,
  title      TEXT NOT NULL DEFAULT '',
  topic      TEXT NOT NULL DEFAULT '',
  is_open    INTEGER NOT NULL DEFAULT 0,
  created_by TEXT NOT NULL REFERENCES users(id),
  created_at INTEGER NOT NULL,
  last_seq   INTEGER NOT NULL DEFAULT 0,
  -- Both user ids in a fixed order, so a pair can only have one direct chat.
  direct_key TEXT UNIQUE
);

CREATE TABLE members (
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  user_id         TEXT NOT NULL REFERENCES users(id),
  role            TEXT NOT NULL,
  read_seq        INTEGER NOT NULL DEFAULT 0,
  delivered_seq   INTEGER NOT NULL DEFAULT 0,
  -- Messages up to this one were sent before the member joined.
  visible_from    INTEGER NOT NULL DEFAULT 0,
  joined_at       INTEGER NOT NULL,
  PRIMARY KEY (conversation_id, user_id)
) WITHOUT ROWID;
CREATE INDEX members_user ON members(user_id);

CREATE TABLE attachments (
  id         TEXT PRIMARY KEY,
  owner_id   TEXT NOT NULL REFERENCES users(id),
  mime_type  TEXT NOT NULL,
  size       INTEGER NOT NULL,
  width      INTEGER,
  height     INTEGER,
  created_at INTEGER NOT NULL
);

CREATE TABLE messages (
  id              TEXT PRIMARY KEY,
  conversation_id TEXT NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  seq             INTEGER NOT NULL,
  rev             INTEGER NOT NULL,
  sender_id       TEXT NOT NULL REFERENCES users(id),
  kind            TEXT NOT NULL,
  text            TEXT NOT NULL,
  attachment_id   TEXT UNIQUE REFERENCES attachments(id),
  reply_to_id     TEXT,
  created_at      INTEGER NOT NULL,
  edited_at       INTEGER,
  deleted_at      INTEGER,
  UNIQUE (conversation_id, seq)
);
CREATE INDEX messages_rev ON messages(rev);

CREATE TABLE reactions (
  message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES users(id),
  emoji      TEXT NOT NULL,
  PRIMARY KEY (message_id, user_id)
) WITHOUT ROWID;

CREATE TABLE blocks (
  blocker_id TEXT NOT NULL REFERENCES users(id),
  blocked_id TEXT NOT NULL REFERENCES users(id),
  PRIMARY KEY (blocker_id, blocked_id)
) WITHOUT ROWID;
''',
];
