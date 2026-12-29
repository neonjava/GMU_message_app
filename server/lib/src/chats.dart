import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:sqlite3/common.dart' show Row;

import 'accounts.dart';
import 'blob_store.dart';
import 'database.dart';
import 'hub.dart';
import 'ids.dart';
import 'image_info.dart';

const _notFound = ApiError(ErrorCode.notFound, 'That is no longer available');

/// Conversations, messages and images.
///
/// Every public method takes the id of the person asking and checks what they
/// are allowed to do. Something they may not see is reported as "not found",
/// so ids cannot be probed.
class Chats {
  Chats(this._db, this._hub, this._accounts, this._blobs, this._clock);

  final Database _db;
  final Hub _hub;
  final Accounts _accounts;
  final BlobStore _blobs;
  final DateTime Function() _clock;

  static const _syncPageSize = 500;

  int get _now => _clock().millisecondsSinceEpoch;

  // Conversations ------------------------------------------------------------

  Conversation openDirect(String userId, String otherId) {
    if (userId == otherId) {
      throw const ApiError(ErrorCode.invalid, 'Pick someone else to message');
    }
    if (_accounts.user(otherId).isDeleted) throw _notFound;
    final key = ([userId, otherId]..sort()).join(':');
    return _db.transaction(() {
      final existing = _db.selectOne(
        'SELECT id FROM conversations WHERE direct_key = ?',
        [key],
      );
      if (existing != null) return _view(existing['id'] as String, userId);
      final id = newId();
      _db.execute(
        'INSERT INTO conversations (id, kind, created_by, created_at, '
        "direct_key) VALUES (?, 'direct', ?, ?, ?)",
        [id, userId, _now, key],
      );
      _addMember(id, userId, MemberRole.member);
      _addMember(id, otherId, MemberRole.member);
      return _view(id, userId);
    });
  }

  Conversation createGroup(
    String userId, {
    required String title,
    required String topic,
    required bool isOpen,
    required Set<String> memberIds,
  }) {
    _checkGroup(title, topic);
    final others = memberIds.difference({userId});
    if (others.length >= Limits.groupMembersMax) throw _groupFull;
    final id = newId();
    _db.transaction(() {
      _db.execute(
        'INSERT INTO conversations (id, kind, title, topic, is_open, '
        "created_by, created_at) VALUES (?, 'group', ?, ?, ?, ?, ?)",
        [id, title.trim(), topic.trim(), isOpen ? 1 : 0, userId, _now],
      );
      _addMember(id, userId, MemberRole.owner);
      for (final other in others) {
        _checkCanAdd(userId, other);
        _addMember(id, other, MemberRole.member);
      }
      _insertSystem(id, userId, '${_name(userId)} created the group');
    });
    _announce(id);
    return _view(id, userId);
  }

  void updateGroup(
    String userId,
    String conversationId, {
    required String title,
    required String topic,
    required bool isOpen,
  }) {
    _requireManager(userId, conversationId);
    _checkGroup(title, topic);
    final before = _row(conversationId);
    _db.transaction(() {
      _db.execute(
        'UPDATE conversations SET title = ?, topic = ?, is_open = ? '
        'WHERE id = ?',
        [title.trim(), topic.trim(), isOpen ? 1 : 0, conversationId],
      );
      if (before['title'] != title.trim()) {
        _insertSystem(
          conversationId,
          userId,
          '${_name(userId)} renamed the group to ${title.trim()}',
        );
      }
    });
    _announce(conversationId);
  }

  List<OpenGroup> openGroups(String userId, String query) => [
    for (final row in _db.select(
      r'''
SELECT c.id, c.title, c.topic, COUNT(m.user_id) AS size,
       MAX(m.user_id = ?1) AS is_member
FROM conversations AS c JOIN members AS m ON m.conversation_id = c.id
WHERE c.is_open = 1
  AND (c.title LIKE ?2 ESCAPE '\' OR c.topic LIKE ?2 ESCAPE '\')
GROUP BY c.id ORDER BY size DESC, c.title LIMIT 50''',
      [userId, likePattern(query.trim())],
    ))
      OpenGroup(
        id: row['id'] as String,
        title: row['title'] as String,
        topic: row['topic'] as String,
        memberCount: row['size'] as int,
        isMember: row['is_member'] == 1,
      ),
  ];

  Conversation join(String userId, String conversationId) {
    final row = _db.selectOne(
      'SELECT is_open FROM conversations WHERE id = ?',
      [conversationId],
    );
    if (row == null || row['is_open'] != 1) throw _notFound;
    if (_member(userId, conversationId) == null) {
      _checkRoom(conversationId, 1);
      _db.transaction(() {
        // Open groups are public, so their history is too.
        _addMember(conversationId, userId, MemberRole.member);
        _insertSystem(conversationId, userId, '${_name(userId)} joined');
      });
      _announce(conversationId);
    }
    return _view(conversationId, userId);
  }

  void addMembers(String userId, String conversationId, Set<String> ids) {
    _requireManager(userId, conversationId);
    final added = [
      for (final id in ids)
        if (_member(id, conversationId) == null) id,
    ];
    if (added.isEmpty) return;
    _checkRoom(conversationId, added.length);
    final group = _row(conversationId);
    // In a private group, what was said before someone arrived stays private.
    final visibleFrom = group['is_open'] == 1 ? 0 : group['last_seq'] as int;
    _db.transaction(() {
      for (final id in added) {
        _checkCanAdd(userId, id);
        _addMember(
          conversationId,
          id,
          MemberRole.member,
          visibleFrom: visibleFrom,
        );
      }
      _insertSystem(
        conversationId,
        userId,
        '${_name(userId)} added ${added.map(_name).join(', ')}',
      );
    });
    _announce(conversationId);
  }

  void removeMember(String userId, String conversationId, String targetId) {
    final me = _requireManager(userId, conversationId);
    final target = _member(targetId, conversationId);
    if (target == null) throw _notFound;
    if (target.role == MemberRole.owner ||
        (target.role == MemberRole.admin && me.role != MemberRole.owner)) {
      throw const ApiError(
        ErrorCode.forbidden,
        'Only the owner can remove an admin',
      );
    }
    _db.transaction(() {
      _dropMember(conversationId, targetId);
      _insertSystem(
        conversationId,
        userId,
        '${_name(userId)} removed ${_name(targetId)}',
      );
    });
    _hub.send(targetId, ConversationRemovedEvent(conversationId));
    _announce(conversationId);
  }

  void setRole(
    String userId,
    String conversationId,
    String targetId,
    MemberRole role,
  ) {
    final me = _requireManager(userId, conversationId);
    final target = _member(targetId, conversationId);
    if (target == null) throw _notFound;
    if (me.role != MemberRole.owner ||
        target.role == MemberRole.owner ||
        role == MemberRole.owner) {
      throw const ApiError(
        ErrorCode.forbidden,
        'Only the owner can choose admins',
      );
    }
    _setRole(conversationId, targetId, role);
    _announce(conversationId);
  }

  void leave(String userId, String conversationId) {
    final me = _requireMember(userId, conversationId);
    if (_row(conversationId)['kind'] != 'group') {
      throw const ApiError(ErrorCode.invalid, 'Only groups can be left');
    }
    _db.transaction(() {
      _dropMember(conversationId, userId);
      final heir = _db.selectOne(
        'SELECT user_id FROM members WHERE conversation_id = ? '
        "ORDER BY role = 'admin' DESC, joined_at LIMIT 1",
        [conversationId],
      );
      if (heir == null) {
        _deleteConversation(conversationId);
        return;
      }
      if (me.role == MemberRole.owner) {
        _setRole(conversationId, heir['user_id'] as String, MemberRole.owner);
      }
      _insertSystem(conversationId, userId, '${_name(userId)} left');
    });
    _hub.send(userId, ConversationRemovedEvent(conversationId));
    _announce(conversationId);
  }

  void leaveAllGroups(String userId) {
    final groups = _db.select(
      'SELECT c.id FROM conversations AS c '
      'JOIN members AS m ON m.conversation_id = c.id '
      "WHERE m.user_id = ? AND c.kind = 'group'",
      [userId],
    );
    for (final row in groups) {
      leave(userId, row['id'] as String);
    }
  }

  // Messages -----------------------------------------------------------------

  /// Stores and delivers a message. Repeating a call with the same [id] gives
  /// back the stored message, so a device can retry without sending twice.
  Message send(
    String userId,
    String conversationId, {
    required String id,
    required String text,
    String? replyToId,
    String? attachmentId,
  }) {
    _requireMember(userId, conversationId);
    final body = text.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(id)) {
      throw const ApiError(ErrorCode.invalid, 'That message id is not valid');
    }
    _checkText(body, allowEmpty: attachmentId != null);

    final duplicate = _db.selectOne('SELECT * FROM messages WHERE id = ?', [
      id,
    ]);
    if (duplicate != null) {
      if (duplicate['sender_id'] != userId ||
          duplicate['conversation_id'] != conversationId) {
        throw const ApiError(ErrorCode.conflict, 'That message id is in use');
      }
      return _message(duplicate);
    }

    final isDirect = _row(conversationId)['kind'] == 'direct';
    if (isDirect) _checkCanMessage(userId, conversationId);
    if (attachmentId != null) _checkOwnAttachment(userId, attachmentId);
    if (replyToId != null) {
      final target = _visibleMessage(userId, replyToId);
      if (target.conversationId != conversationId) throw _notFound;
    }

    final message = _db.transaction(
      () => _insert(
        id: id,
        conversationId: conversationId,
        senderId: userId,
        kind: attachmentId == null ? MessageKind.text : MessageKind.image,
        text: body,
        replyToId: replyToId,
        attachmentId: attachmentId,
      ),
    );
    // A direct chat stays invisible to the other person until something is
    // said in it. This is the moment it appears.
    if (isDirect && message.seq == 1) _announce(conversationId);
    _deliver(message);
    return message;
  }

  Message edit(String userId, String messageId, String text) {
    final message = _visibleMessage(userId, messageId);
    if (message.senderId != userId || message.kind == MessageKind.system) {
      throw const ApiError(
        ErrorCode.forbidden,
        'You can only edit your own messages',
      );
    }
    if (_clock().difference(message.createdAt) > Limits.editWindow) {
      throw ApiError(
        ErrorCode.forbidden,
        'Messages can be edited for ${Limits.editWindow.inMinutes} minutes',
      );
    }
    final body = text.trim();
    _checkText(body, allowEmpty: message.kind == MessageKind.image);
    if (body == message.text) return message;
    return _change(messageId, 'text = ?, edited_at = ?', [body, _now]);
  }

  Message delete(String userId, String messageId) {
    final message = _visibleMessage(userId, messageId);
    final isManager = _member(userId, message.conversationId)!.canManage;
    if (message.kind == MessageKind.system ||
        (message.senderId != userId && !isManager)) {
      throw const ApiError(
        ErrorCode.forbidden,
        'You can only delete your own messages',
      );
    }
    // The text goes too: "deleted" should not mean "hidden by the app".
    final deleted = _db.transaction(() {
      _db.execute('DELETE FROM reactions WHERE message_id = ?', [messageId]);
      final result = _change(
        messageId,
        "text = '', attachment_id = NULL, deleted_at = ?",
        [_now],
      );
      if (message.attachment case final attachment?) {
        _deleteAttachment(attachment.id);
      }
      return result;
    });
    return deleted;
  }

  Message react(String userId, String messageId, String? emoji) {
    final message = _visibleMessage(userId, messageId);
    if (message.kind == MessageKind.system) throw _notFound;
    if (emoji != null && !allowedReactions.contains(emoji)) {
      throw const ApiError(ErrorCode.invalid, 'That reaction is not available');
    }
    if (message.reactions[userId] == emoji) return message;
    if (_row(message.conversationId)['kind'] == 'direct') {
      _checkCanMessage(userId, message.conversationId);
    }
    return _db.transaction(() {
      if (emoji == null) {
        _db.execute(
          'DELETE FROM reactions WHERE message_id = ? AND user_id = ?',
          [messageId, userId],
        );
      } else {
        _db.execute('INSERT OR REPLACE INTO reactions VALUES (?, ?, ?)', [
          messageId,
          userId,
          emoji,
        ]);
      }
      return _change(messageId, null, const []);
    });
  }

  MessagePage history(
    String userId,
    String conversationId, {
    int? before,
    int limit = Limits.pageSize,
  }) {
    _requireMember(userId, conversationId);
    final size = limit.clamp(1, 100);
    final rows = _db.select(
      'SELECT msg.* FROM messages AS msg '
      'JOIN members AS m ON m.conversation_id = msg.conversation_id '
      'AND m.user_id = ? '
      'WHERE msg.conversation_id = ? AND msg.seq > m.visible_from '
      'AND msg.seq < ? ORDER BY msg.seq DESC LIMIT ?',
      [userId, conversationId, before ?? 1 << 50, size + 1],
    );
    return MessagePage(
      hasMore: rows.length > size,
      messages: _messages(rows.take(size)).reversed.toList(),
    );
  }

  List<Message> search(String userId, String query) {
    final text = query.trim();
    if (text.length < 2) return const [];
    return _messages(
      _db.select(
        r'''
SELECT msg.* FROM messages AS msg
JOIN members AS m ON m.conversation_id = msg.conversation_id
  AND m.user_id = ?1 AND msg.seq > m.visible_from
WHERE msg.text LIKE ?2 ESCAPE '\' AND msg.kind <> 'system'
  AND msg.deleted_at IS NULL
ORDER BY msg.created_at DESC LIMIT 50''',
        [userId, likePattern(text)],
      ),
    );
  }

  void markRead(String userId, String conversationId, int seq) =>
      _advance(userId, conversationId, read: seq);

  void markDelivered(String userId, String conversationId, int seq) =>
      _advance(userId, conversationId, delivered: seq);

  void _advance(
    String userId,
    String conversationId, {
    int read = 0,
    int delivered = 0,
  }) {
    final before = _requireMember(userId, conversationId);
    final lastSeq = _row(conversationId)['last_seq'] as int;
    final after = before.advance(
      read: read.clamp(0, lastSeq),
      delivered: delivered.clamp(0, lastSeq),
    );
    if (after.readSeq == before.readSeq &&
        after.deliveredSeq == before.deliveredSeq) {
      return;
    }
    _db.execute(
      'UPDATE members SET read_seq = ?, delivered_seq = ? '
      'WHERE conversation_id = ? AND user_id = ?',
      [after.readSeq, after.deliveredSeq, conversationId, userId],
    );
    _hub.sendAll(
      _memberIds(conversationId),
      ReceiptEvent(
        conversationId: conversationId,
        userId: userId,
        readSeq: after.readSeq,
        deliveredSeq: after.deliveredSeq,
      ),
    );
  }

  void typing(String userId, String conversationId) {
    _requireMember(userId, conversationId);
    final row = _row(conversationId);
    if (row['kind'] == 'direct') {
      if (row['last_seq'] == 0) return;
      _checkCanMessage(userId, conversationId);
    }
    _hub.sendAll(
      _memberIds(conversationId).where((id) => id != userId),
      TypingEvent(conversationId: conversationId, userId: userId),
    );
  }

  SyncPage sync(String userId, int since) {
    final conversations = [
      for (final row in _db.select(
        'SELECT c.id FROM conversations AS c '
        'JOIN members AS m ON m.conversation_id = c.id '
        'WHERE m.user_id = ?1 AND (c.last_seq > 0 OR c.created_by = ?1)',
        [userId],
      ))
        _view(row['id'] as String, userId),
    ];
    // A new device starts from the summaries and loads history as it scrolls.
    final rows = since == 0
        ? const <Row>[]
        : _db.select(
            'SELECT msg.* FROM messages AS msg '
            'JOIN members AS m ON m.conversation_id = msg.conversation_id '
            'AND m.user_id = ? AND msg.seq > m.visible_from '
            'WHERE msg.rev > ? ORDER BY msg.rev LIMIT ?',
            [userId, since, _syncPageSize + 1],
          );
    final hasMore = rows.length > _syncPageSize;
    final messages = _messages(rows.take(_syncPageSize));
    final people = _db.select(
      '''
SELECT DISTINCT user_id FROM members WHERE conversation_id IN
  (SELECT conversation_id FROM members WHERE user_id = ?1)
UNION
SELECT DISTINCT sender_id FROM messages WHERE conversation_id IN
  (SELECT conversation_id FROM members WHERE user_id = ?1)''',
      [userId],
    );
    return SyncPage(
      cursor: hasMore ? messages.last.rev : _db.currentRev,
      hasMore: hasMore,
      conversations: conversations,
      users: _accounts.users({
        userId,
        for (final row in people) row['user_id'] as String,
      }),
      messages: messages,
      blockedIds: _accounts.blockedIds(userId),
    );
  }

  // Images -------------------------------------------------------------------

  Future<Attachment> upload(String userId, Uint8List bytes) async {
    final image = cleanImage(bytes);
    if (image == null) {
      throw const ApiError(
        ErrorCode.invalid,
        'Choose a JPEG, PNG, GIF or WebP image',
      );
    }
    final attachment = Attachment(
      id: newId(),
      mimeType: image.mimeType,
      size: image.bytes.length,
      width: image.width,
      height: image.height,
    );
    await _blobs.write(attachment.id, image.bytes);
    _db.execute('INSERT INTO attachments VALUES (?, ?, ?, ?, ?, ?, ?)', [
      attachment.id,
      userId,
      attachment.mimeType,
      attachment.size,
      attachment.width,
      attachment.height,
      _now,
    ]);
    return attachment;
  }

  Future<({String mimeType, Uint8List bytes})> download(
    String userId,
    String attachmentId,
  ) async {
    final row = _db.selectOne(
      '''
SELECT a.mime_type FROM attachments AS a
LEFT JOIN messages AS msg ON msg.attachment_id = a.id
LEFT JOIN members AS m ON m.conversation_id = msg.conversation_id
  AND m.user_id = ?1 AND msg.seq > m.visible_from
WHERE a.id = ?2 AND (a.owner_id = ?1 OR m.user_id IS NOT NULL)''',
      [userId, attachmentId],
    );
    final bytes = row == null ? null : await _blobs.read(attachmentId);
    if (bytes == null) throw _notFound;
    return (mimeType: row!['mime_type'] as String, bytes: bytes);
  }

  /// Uploads that were never sent, for example because the app was closed.
  void deleteAbandonedUploads() {
    final cutoff = _now - const Duration(days: 1).inMilliseconds;
    final rows = _db.select(
      'SELECT id FROM attachments WHERE created_at < ? AND id NOT IN '
      '(SELECT attachment_id FROM messages WHERE attachment_id IS NOT NULL)',
      [cutoff],
    );
    for (final row in rows) {
      _deleteAttachment(row['id'] as String);
    }
  }

  void _deleteAttachment(String id) {
    _db.execute('DELETE FROM attachments WHERE id = ?', [id]);
    unawaited(_blobs.delete(id));
  }

  // Rules --------------------------------------------------------------------

  Member _requireMember(String userId, String conversationId) {
    final member = _member(userId, conversationId);
    if (member == null) throw _notFound;
    return member;
  }

  Member _requireManager(String userId, String conversationId) {
    final member = _requireMember(userId, conversationId);
    if (!member.canManage) {
      throw const ApiError(
        ErrorCode.forbidden,
        'Only group admins can do that',
      );
    }
    return member;
  }

  void _checkCanMessage(String userId, String conversationId) {
    final otherId = _memberIds(conversationId).firstWhere((id) => id != userId);
    if (_accounts.user(otherId).isDeleted) {
      throw const ApiError(ErrorCode.forbidden, 'This account was deleted');
    }
    if (_accounts.isBlockedBetween(userId, otherId)) {
      throw const ApiError(
        ErrorCode.forbidden,
        'You cannot message this person',
      );
    }
  }

  void _checkCanAdd(String userId, String targetId) {
    final target = _accounts.user(targetId);
    if (target.isDeleted || _accounts.isBlockedBetween(userId, targetId)) {
      throw ApiError(
        ErrorCode.forbidden,
        'You cannot add ${target.displayName}',
      );
    }
  }

  static const _groupFull = ApiError(
    ErrorCode.invalid,
    'A group can have at most ${Limits.groupMembersMax} people',
  );

  void _checkRoom(String conversationId, int extra) {
    if (_memberIds(conversationId).length + extra > Limits.groupMembersMax) {
      throw _groupFull;
    }
  }

  static void _checkGroup(String title, String topic) {
    final problem =
        Validate.groupTitle(title) ??
        Validate.optional(topic, Limits.groupTopicMax);
    if (problem != null) throw ApiError(ErrorCode.invalid, problem);
  }

  static void _checkText(String text, {required bool allowEmpty}) {
    if (text.isEmpty && !allowEmpty) {
      throw const ApiError(ErrorCode.invalid, 'Write something first');
    }
    if (text.length > Limits.messageMax) {
      throw const ApiError(
        ErrorCode.invalid,
        'Messages can have at most ${Limits.messageMax} characters',
      );
    }
  }

  void _checkOwnAttachment(String userId, String attachmentId) {
    final row = _db.selectOne(
      'SELECT 1 FROM attachments WHERE id = ? AND owner_id = ? '
      'AND id NOT IN (SELECT attachment_id FROM messages '
      'WHERE attachment_id IS NOT NULL)',
      [attachmentId, userId],
    );
    if (row == null) throw _notFound;
  }

  // Storage helpers ----------------------------------------------------------

  String _name(String userId) => _accounts.user(userId).displayName;

  Row _row(String conversationId) => _db.selectOne(
    'SELECT * FROM conversations WHERE id = ?',
    [conversationId],
  )!;

  Member? _member(String userId, String conversationId) {
    final row = _db.selectOne(
      'SELECT * FROM members WHERE conversation_id = ? AND user_id = ?',
      [conversationId, userId],
    );
    return row == null ? null : _memberFrom(row);
  }

  static Member _memberFrom(Row row) => Member(
    userId: row['user_id'] as String,
    role: MemberRole.values.byName(row['role'] as String),
    readSeq: row['read_seq'] as int,
    deliveredSeq: row['delivered_seq'] as int,
  );

  List<String> _memberIds(String conversationId) => [
    for (final row in _db.select(
      'SELECT user_id FROM members WHERE conversation_id = ?',
      [conversationId],
    ))
      row['user_id'] as String,
  ];

  void _addMember(
    String conversationId,
    String userId,
    MemberRole role, {
    int visibleFrom = 0,
  }) {
    // Nobody wants a thousand unread messages for joining a group.
    final lastSeq = _row(conversationId)['last_seq'] as int;
    _db.execute('INSERT INTO members VALUES (?, ?, ?, ?, ?, ?, ?)', [
      conversationId,
      userId,
      role.name,
      lastSeq,
      lastSeq,
      visibleFrom,
      _now,
    ]);
  }

  void _dropMember(String conversationId, String userId) => _db.execute(
    'DELETE FROM members WHERE conversation_id = ? AND user_id = ?',
    [conversationId, userId],
  );

  void _setRole(String conversationId, String userId, MemberRole role) =>
      _db.execute(
        'UPDATE members SET role = ? WHERE conversation_id = ? AND user_id = ?',
        [role.name, conversationId, userId],
      );

  void _deleteConversation(String conversationId) {
    final images = _db.select(
      'SELECT attachment_id FROM messages '
      'WHERE conversation_id = ? AND attachment_id IS NOT NULL',
      [conversationId],
    );
    _db.execute('DELETE FROM conversations WHERE id = ?', [conversationId]);
    for (final row in images) {
      _deleteAttachment(row['attachment_id'] as String);
    }
  }

  /// The conversation as [userId] sees it.
  Conversation _view(String conversationId, String userId) {
    final row = _row(conversationId);
    final viewer = _db.selectOne(
      '''
SELECT (SELECT COUNT(*) FROM messages AS msg
        WHERE msg.conversation_id = m.conversation_id
          AND msg.seq > MAX(m.read_seq, m.visible_from)
          AND msg.sender_id <> m.user_id AND msg.kind <> 'system'
          AND msg.deleted_at IS NULL) AS unread,
       (SELECT msg.id FROM messages AS msg
        WHERE msg.conversation_id = m.conversation_id
          AND msg.seq > m.visible_from
        ORDER BY msg.seq DESC LIMIT 1) AS last_id
FROM members AS m WHERE m.conversation_id = ? AND m.user_id = ?''',
      [conversationId, userId],
    )!;
    final lastId = viewer['last_id'] as String?;
    return Conversation(
      id: conversationId,
      kind: ConversationKind.values.byName(row['kind'] as String),
      title: row['title'] as String,
      topic: row['topic'] as String,
      isOpen: row['is_open'] == 1,
      createdAt: timeOf(row['created_at'])!,
      lastSeq: row['last_seq'] as int,
      unread: viewer['unread'] as int,
      lastMessage: lastId == null ? null : _messageById(lastId),
      members: [
        for (final member in _db.select(
          'SELECT * FROM members WHERE conversation_id = ? ORDER BY joined_at',
          [conversationId],
        ))
          _memberFrom(member),
      ],
    );
  }

  /// Sends everyone their own up-to-date view of a conversation.
  void _announce(String conversationId) {
    final ids = _memberIds(conversationId);
    if (ids.isEmpty) return;
    final users = _accounts.users(ids);
    for (final id in ids.where(_hub.isOnline)) {
      _hub.send(id, ConversationEvent(_view(conversationId, id), users));
    }
  }

  void _deliver(Message message) =>
      _hub.sendAll(_memberIds(message.conversationId), MessageEvent(message));

  void _insertSystem(String conversationId, String actorId, String text) =>
      _insert(
        id: newId(),
        conversationId: conversationId,
        senderId: actorId,
        kind: MessageKind.system,
        text: text,
      );

  Message _insert({
    required String id,
    required String conversationId,
    required String senderId,
    required MessageKind kind,
    required String text,
    String? replyToId,
    String? attachmentId,
  }) {
    final seq =
        _db.selectOne(
              'UPDATE conversations SET last_seq = last_seq + 1 '
              'WHERE id = ? RETURNING last_seq',
              [conversationId],
            )!['last_seq']
            as int;
    _db.execute(
      'INSERT INTO messages (id, conversation_id, seq, rev, sender_id, kind, '
      'text, reply_to_id, attachment_id, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        conversationId,
        seq,
        _db.nextRev(),
        senderId,
        kind.name,
        text,
        replyToId,
        attachmentId,
        _now,
      ],
    );
    // Writing a message means having seen the ones before it.
    _db.execute(
      'UPDATE members SET read_seq = ?1, delivered_seq = ?1 '
      'WHERE conversation_id = ?2 AND user_id = ?3',
      [seq, conversationId, senderId],
    );
    return _messageById(id);
  }

  /// Applies a change, moves the message to the front of the sync order and
  /// tells everyone. [assignments] is always a constant from this file.
  Message _change(String messageId, String? assignments, List<Object?> args) {
    final set = assignments == null ? '' : '$assignments, ';
    _db.execute('UPDATE messages SET ${set}rev = ? WHERE id = ?', [
      ...args,
      _db.nextRev(),
      messageId,
    ]);
    final message = _messageById(messageId);
    _deliver(message);
    return message;
  }

  Message _visibleMessage(String userId, String messageId) {
    final row = _db.selectOne(
      'SELECT msg.* FROM messages AS msg '
      'JOIN members AS m ON m.conversation_id = msg.conversation_id '
      'AND m.user_id = ? AND msg.seq > m.visible_from '
      'WHERE msg.id = ? AND msg.deleted_at IS NULL',
      [userId, messageId],
    );
    if (row == null) throw _notFound;
    return _message(row);
  }

  Message _messageById(String id) =>
      _message(_db.selectOne('SELECT * FROM messages WHERE id = ?', [id])!);

  Message _message(Row row) => _messages([row]).single;

  /// Builds messages with their reactions and images in two extra queries,
  /// however many messages there are.
  List<Message> _messages(Iterable<Row> rows) {
    final ids = jsonEncode([for (final row in rows) row['id']]);
    final reactions = <String, Map<String, String>>{};
    for (final row in _db.select(
      'SELECT * FROM reactions '
      'WHERE message_id IN (SELECT value FROM json_each(?))',
      [ids],
    )) {
      (reactions[row['message_id'] as String] ??= {})[row['user_id']
              as String] =
          row['emoji'] as String;
    }
    final attachments = {
      for (final row in _db.select(
        'SELECT a.* FROM attachments AS a '
        'JOIN messages AS msg ON msg.attachment_id = a.id '
        'WHERE msg.id IN (SELECT value FROM json_each(?))',
        [ids],
      ))
        row['id'] as String: Attachment(
          id: row['id'] as String,
          mimeType: row['mime_type'] as String,
          size: row['size'] as int,
          width: row['width'] as int?,
          height: row['height'] as int?,
        ),
    };
    return [
      for (final row in rows)
        Message(
          id: row['id'] as String,
          conversationId: row['conversation_id'] as String,
          seq: row['seq'] as int,
          rev: row['rev'] as int,
          senderId: row['sender_id'] as String,
          kind: MessageKind.values.byName(row['kind'] as String),
          text: row['text'] as String,
          createdAt: timeOf(row['created_at'])!,
          attachment: attachments[row['attachment_id']],
          replyToId: row['reply_to_id'] as String?,
          editedAt: timeOf(row['edited_at']),
          deletedAt: timeOf(row['deleted_at']),
          reactions: reactions[row['id']] ?? const {},
        ),
    ];
  }
}
