import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:stream_channel/stream_channel.dart';

import 'api_client.dart';
import 'local_store.dart';
import 'outgoing_message.dart';

enum ConnectionStatus { connecting, online, offline }

/// Everything a signed-in person sees, kept up to date.
///
/// Screens read from here and never talk to the server about messages
/// themselves. Data flows one way: the server's answer or event arrives, the
/// maps below change, and [notifyListeners] redraws whatever depends on them.
///
/// The rule that keeps history correct: for each conversation, [_messages]
/// holds an unbroken run ending at the newest message. Scrolling up extends
/// the run at the old end, and sync extends it at the new end.
class ChatStore extends ChangeNotifier {
  ChatStore({
    required this.api,
    required this.meId,
    required this._local,
    required this.onSignedOut,
    User? me,
    @visibleForTesting this.firstRetry = const Duration(seconds: 1),
  }) {
    if (me != null) _users[me.id] = me;
    _restore();
    unawaited(_stayConnected());
  }

  final ApiClient api;
  final String meId;

  /// Called when the server no longer accepts this device's sign-in.
  final VoidCallback onSignedOut;
  final Duration firstRetry;
  final LocalStore _local;

  final _conversations = <String, Conversation>{};
  final _users = <String, User>{};
  final _messages = <String, List<Message>>{};
  final _outbox = <OutgoingMessage>[];
  final _online = <String>{};
  final _blocked = <String>{};
  final _typing = <String, Map<String, Timer>>{};
  final _reachedStart = <String>{};
  final _loadingHistory = <String>{};

  /// Unsent text per conversation, so switching chats does not lose it.
  final drafts = <String, String>{};

  var _status = ConnectionStatus.connecting;
  var _cursor = 0;
  var _isSynced = false;
  var _isDisposed = false;
  var _isFlushing = false;
  StreamChannel<Object?>? _channel;
  Completer<void>? _retryNow;
  Timer? _flushAgain;

  static const _keptPerConversation = 200;
  static const _typingLasts = Duration(seconds: 5);

  // Reading ------------------------------------------------------------------

  ConnectionStatus get status => _status;

  /// False until the first sync, when an empty list means "still loading".
  bool get isReady => _isSynced || _conversations.isNotEmpty;

  User get me => user(meId);

  /// Newest activity first.
  List<Conversation> get conversations {
    DateTime activity(Conversation c) {
      final waiting = _outbox.lastWhereOrNull((m) => m.conversationId == c.id);
      return waiting?.createdAt ?? c.lastMessage?.createdAt ?? c.createdAt;
    }

    return _conversations.values.toList()
      ..sort((a, b) => activity(b).compareTo(activity(a)));
  }

  Conversation? conversation(String id) => _conversations[id];

  int get totalUnread =>
      _conversations.values.fold(0, (sum, c) => sum + c.unread);

  User user(String id) =>
      _users[id] ?? User(id: id, username: '', displayName: 'Someone');

  /// The other person in a direct chat.
  User other(Conversation chat) =>
      user(chat.members.firstWhere((m) => m.userId != meId).userId);

  String titleOf(Conversation chat) =>
      chat.isDirect ? other(chat).displayName : chat.title;

  List<Message> messages(String conversationId) =>
      UnmodifiableListView(_messages[conversationId] ?? const []);

  Message? message(String conversationId, String messageId) =>
      _messages[conversationId]?.lastWhereOrNull((m) => m.id == messageId);

  List<OutgoingMessage> outgoing(String conversationId) => [
    for (final item in _outbox)
      if (item.conversationId == conversationId) item,
  ];

  bool isOnline(String userId) =>
      _status == ConnectionStatus.online && _online.contains(userId);

  bool isBlocked(String userId) => _blocked.contains(userId);

  List<User> typingIn(String conversationId) => [
    for (final id in _typing[conversationId]?.keys ?? const <String>[])
      user(id),
  ];

  bool hasOlder(String conversationId) =>
      !_reachedStart.contains(conversationId) &&
      (_messages[conversationId]?.firstOrNull?.seq ?? 1) > 1;

  /// People already known from shared conversations.
  List<User> get contacts =>
      _users.values.where((u) => u.id != meId && !u.isDeleted).toList()
        ..sort((a, b) => a.displayName.compareTo(b.displayName));

  // Sending ------------------------------------------------------------------

  /// Shows the message right away and sends it as soon as there is a
  /// connection, even if that is after the app was restarted.
  void send(
    String conversationId,
    String text, {
    String? replyToId,
    Uint8List? image,
  }) {
    final item = OutgoingMessage(
      conversationId: conversationId,
      text: text.trim(),
      createdAt: DateTime.now(),
      replyToId: replyToId,
      image: image,
    );
    _outbox.add(item);
    unawaited(_local.put('outgoing/${item.id}', item.toJson()));
    notifyListeners();
    unawaited(_flushOutbox());
  }

  void retry(OutgoingMessage item) {
    item.problem = null;
    unawaited(_local.put('outgoing/${item.id}', item.toJson()));
    notifyListeners();
    unawaited(_flushOutbox());
  }

  void discard(OutgoingMessage item) {
    _dropOutgoing(item.id);
    notifyListeners();
  }

  /// Sends waiting messages one at a time, which keeps them in order.
  Future<void> _flushOutbox() async {
    if (_isFlushing) return;
    _isFlushing = true;
    try {
      while (!_isDisposed) {
        final item = _outbox.firstWhereOrNull((m) => m.problem == null);
        if (item == null) return;
        try {
          if (item.image case final image?) {
            item.attachmentId ??= (await api.upload(image)).id;
          }
          final sent = await api.send(
            item.conversationId,
            id: item.id,
            text: item.text,
            replyToId: item.replyToId,
            attachmentId: item.attachmentId,
          );
          if (_isDisposed) return;
          _apply(sent);
          _dropOutgoing(item.id); // Also when the group was left meanwhile.
        } on Unreachable {
          // Usually the socket drops too, and reconnecting sends the rest. If
          // only this request failed, nothing else would try again.
          if (_status == ConnectionStatus.online) {
            _flushAgain?.cancel();
            _flushAgain = Timer(const Duration(seconds: 5), _flushOutbox);
          }
          return;
        } on ApiError catch (error) {
          if (_isDisposed) return;
          if (error.code == ErrorCode.rateLimited) {
            await Future<void>.delayed(const Duration(seconds: 5));
            continue;
          }
          item.problem = error.message;
          unawaited(_local.put('outgoing/${item.id}', item.toJson()));
        }
        notifyListeners();
      }
    } finally {
      _isFlushing = false;
    }
  }

  void _dropOutgoing(String id) {
    if (!_outbox.any((item) => item.id == id)) return;
    _outbox.removeWhere((item) => item.id == id);
    unawaited(_local.remove('outgoing/$id'));
  }

  // Actions that need an answer. They throw ApiError or Unreachable. ---------

  Future<void> edit(Message message, String text) async =>
      _applyAndNotify(await api.editMessage(message.id, text));

  Future<void> delete(Message message) async =>
      _applyAndNotify(await api.deleteMessage(message.id));

  /// Picking the reaction you already have takes it away.
  Future<void> react(Message message, String emoji) async => _applyAndNotify(
    await api.react(
      message.id,
      message.reactions[meId] == emoji ? null : emoji,
    ),
  );

  Future<Conversation> openDirect(User other) async {
    _users.putIfAbsent(other.id, () => other);
    return _adopt(await api.openDirect(other.id));
  }

  Future<Conversation> createGroup({
    required String title,
    required String topic,
    required bool isOpen,
    required List<User> members,
  }) async {
    for (final member in members) {
      _users.putIfAbsent(member.id, () => member);
    }
    return _adopt(
      await api.createGroup(
        title: title,
        topic: topic,
        isOpen: isOpen,
        userIds: [for (final member in members) member.id],
      ),
    );
  }

  Future<Conversation> join(String conversationId) async {
    final joined = _adopt(await api.join(conversationId));
    // Most of its members are strangers to this device until the next sync.
    await _sync();
    return joined;
  }

  Conversation _adopt(Conversation chat) {
    _putConversation(chat);
    if (chat.lastMessage case final last?) _insert(last);
    notifyListeners();
    return chat;
  }

  Future<void> leave(String conversationId) async {
    await api.leave(conversationId);
    _forget(conversationId);
    notifyListeners();
  }

  Future<void> updateProfile({
    required String displayName,
    required String headline,
    required String about,
    required int colour,
  }) async {
    _putUser(
      await api.updateProfile(
        displayName: displayName,
        headline: headline,
        about: about,
        colour: colour,
      ),
    );
    notifyListeners();
  }

  Future<void> setBlocked(String userId, {required bool blocked}) async {
    await api.setBlocked(userId, blocked: blocked);
    blocked ? _blocked.add(userId) : _blocked.remove(userId);
    notifyListeners();
  }

  Future<void> loadOlder(String conversationId) async {
    if (!hasOlder(conversationId) || !_loadingHistory.add(conversationId)) {
      return;
    }
    try {
      final oldest = _messages[conversationId]?.firstOrNull?.seq;
      final page = await api.history(conversationId, before: oldest);
      if (_isDisposed || !_conversations.containsKey(conversationId)) return;
      final run = _messages[conversationId] ??= [];
      final first = run.firstOrNull?.seq ?? 1 << 50;
      run.insertAll(0, page.messages.where((m) => m.seq < first));
      if (!page.hasMore) _reachedStart.add(conversationId);
      notifyListeners();
    } on Unreachable {
      // Scrolling again asks again.
    } on ApiError {
      // Removed from the group in the meantime. An event will follow.
    } finally {
      _loadingHistory.remove(conversationId);
    }
  }

  /// Loads history back to the message at [seq], for jumping to it.
  Future<bool> loadBackTo(String conversationId, int seq) async {
    while ((_messages[conversationId]?.firstOrNull?.seq ?? 1 << 50) > seq) {
      final before = _messages[conversationId]?.length ?? 0;
      await loadOlder(conversationId);
      if ((_messages[conversationId]?.length ?? 0) == before) return false;
    }
    return true;
  }

  void markRead(String conversationId) {
    final chat = _conversations[conversationId];
    final mine = chat?.member(meId);
    if (chat == null || mine == null) return;
    if (mine.readSeq >= chat.lastSeq && chat.unread == 0) return;
    _putConversation(
      _withReceipt(chat, meId, read: chat.lastSeq).copyWith(unread: 0),
    );
    notifyListeners();
    // If this fails, the next sync still shows it as unread. That is the safe
    // way to be wrong.
    unawaited(_ignoreFailure(api.markRead(conversationId, chat.lastSeq)));
  }

  DateTime? _lastTypingSent;

  void sendTyping(String conversationId) {
    final now = DateTime.now();
    final last = _lastTypingSent;
    if (last != null && now.difference(last).inSeconds < 3) return;
    _lastTypingSent = now;
    _sendFrame(ClientFrame.typing(conversationId));
  }

  // Staying connected --------------------------------------------------------

  /// Skips the wait before the next attempt, for example when the app comes
  /// back to the front.
  void reconnectNow() {
    if (_retryNow case final retry? when !retry.isCompleted) retry.complete();
  }

  Future<void> _stayConnected() async {
    var wait = firstRetry;
    while (!_isDisposed) {
      _setStatus(ConnectionStatus.connecting);
      try {
        await _connectOnce(onOnline: () => wait = firstRetry);
      } on ApiError catch (error) {
        if (error.code == ErrorCode.unauthenticated) {
          if (!_isDisposed) onSignedOut();
          return;
        }
      } on Object catch (error) {
        debugPrint('Connection lost: $error');
      }
      if (_isDisposed) return;
      _online.clear();
      _setStatus(ConnectionStatus.offline);
      // The random part keeps everyone from reconnecting in the same
      // instant after the server restarts.
      final jitter = Random().nextInt(wait.inMilliseconds ~/ 2 + 1);
      final retry = _retryNow = Completer<void>();
      await Future.any([
        retry.future,
        Future<void>.delayed(wait + Duration(milliseconds: jitter)),
      ]);
      _retryNow = null;
      wait = Duration(seconds: min(wait.inSeconds * 2 + 1, 30));
    }
  }

  /// Returns when the connection ends.
  Future<void> _connectOnce({required VoidCallback onOnline}) async {
    final channel = _channel = await api.backend.connect();
    if (_isDisposed) return channel.sink.close();
    final ready = Completer<void>();
    final closed = Completer<void>();
    channel.stream.listen(
      (raw) {
        if (_isDisposed) return;
        final event = _decode(raw);
        if (event is ReadyEvent && !ready.isCompleted) ready.complete();
        if (event != null) _onEvent(event);
      },
      onError: (Object _) {},
      onDone: closed.complete,
    );
    _sendFrame(ClientFrame.auth(api.token ?? ''));
    try {
      await Future.any([ready.future, closed.future]);
      // First the socket, then the sync. The other way round, a message sent
      // between the two would be missed.
      await _sync();
      if (closed.isCompleted || _isDisposed) return;
      onOnline();
      _setStatus(ConnectionStatus.online);
      unawaited(_flushOutbox());
      await closed.future;
    } finally {
      _channel = null;
      unawaited(channel.sink.close());
    }
  }

  static ServerEvent? _decode(Object? raw) {
    try {
      return ServerEvent.fromJson(jsonDecode(raw! as String) as Json);
    } on FormatException {
      // A newer server may send events this version does not know.
      return null;
    }
  }

  void _sendFrame(Json frame) => _channel?.sink.add(jsonEncode(frame));

  void _setStatus(ConnectionStatus status) {
    if (_status == status || _isDisposed) return;
    _status = status;
    notifyListeners();
  }

  Future<void> _sync() async {
    while (true) {
      final page = await api.sync(_cursor);
      if (_isDisposed) return;
      page.users.forEach(_putUser);
      _blocked
        ..clear()
        ..addAll(page.blockedIds);
      final current = {for (final chat in page.conversations) chat.id};
      _conversations.keys
          .where((id) => !current.contains(id))
          .toList()
          .forEach(_forget);
      page.messages.forEach(_apply);
      // After the messages, because these unread counts are the final word.
      for (final chat in page.conversations) {
        _putConversation(chat);
        if (chat.lastMessage case final last?) _insert(last);
        _acknowledge(chat);
      }
      _setCursor(page.cursor);
      if (!page.hasMore) break;
    }
    _isSynced = true;
    notifyListeners();
  }

  void _setCursor(int cursor) {
    if (cursor <= _cursor) return;
    _cursor = cursor;
    unawaited(_local.put('cursor', {'value': cursor}));
  }

  // Applying changes ---------------------------------------------------------

  void _onEvent(ServerEvent event) {
    switch (event) {
      case ReadyEvent(:final onlineIds):
        _online
          ..clear()
          ..addAll(onlineIds);
      case MessageEvent(:final message):
        _stopTyping(message.conversationId, message.senderId);
        _apply(message);
        // Before the first sync there may be older changes still to fetch, so
        // the cursor must not jump past them.
        if (_status == ConnectionStatus.online) _setCursor(message.rev);
        if (_conversations[message.conversationId] case final chat?) {
          _acknowledge(chat);
        }
      case ConversationEvent(:final conversation, :final users):
        users.forEach(_putUser);
        _putConversation(conversation);
        if (conversation.lastMessage case final last?) _insert(last);
        _acknowledge(conversation);
      case ConversationRemovedEvent(:final conversationId):
        _forget(conversationId);
      case ReceiptEvent():
        final chat = _conversations[event.conversationId];
        if (chat == null) return;
        final updated = _withReceipt(
          chat,
          event.userId,
          read: event.readSeq,
          delivered: event.deliveredSeq,
        );
        // Read on another device of mine.
        final caughtUp = event.userId == meId && event.readSeq >= chat.lastSeq;
        _putConversation(caughtUp ? updated.copyWith(unread: 0) : updated);
      case TypingEvent(:final conversationId, :final userId):
        _startTyping(conversationId, userId);
      case PresenceEvent(:final userId, :final isOnline, :final lastSeenAt):
        isOnline ? _online.add(userId) : _online.remove(userId);
        if (_users[userId] case final user? when lastSeenAt != null) {
          _putUser(user.copyWith(lastSeenAt: lastSeenAt));
        }
      case UserEvent(:final user):
        _putUser(user);
    }
    notifyListeners();
  }

  void _applyAndNotify(Message message) {
    if (_isDisposed) return;
    _apply(message);
    notifyListeners();
  }

  /// Stores a message and brings its conversation's summary up to date.
  void _apply(Message message) {
    final chat = _conversations[message.conversationId];
    if (chat == null) return;
    _insert(message);
    final isNew = message.seq > chat.lastSeq;
    final last = chat.lastMessage;
    if (!isNew && (last?.id != message.id || last!.rev > message.rev)) return;
    var updated = chat.copyWith(lastMessage: message);
    if (isNew) {
      final counts =
          message.senderId != meId && message.kind != MessageKind.system;
      updated = _withReceipt(
        updated.copyWith(
          lastSeq: message.seq,
          unread: message.senderId == meId ? 0 : chat.unread + (counts ? 1 : 0),
        ),
        message.senderId,
        read: message.seq,
      );
    }
    _putConversation(updated);
  }

  /// Adds a message to the run of its conversation, or replaces an older
  /// version of it.
  void _insert(Message message) {
    // Seeing it come back from the server, by whatever route, means it was
    // sent. Otherwise it would show up twice.
    _dropOutgoing(message.id);
    final run = _messages[message.conversationId] ??= [];
    var at = run.length;
    while (at > 0 && run[at - 1].seq > message.seq) {
      at--;
    }
    if (at > 0 && run[at - 1].seq == message.seq) {
      if (run[at - 1].rev > message.rev) return;
      run[at - 1] = message;
    } else {
      final lastSeq = _conversations[message.conversationId]?.lastSeq ?? 0;
      final isOlderThanRun = run.isEmpty
          ? message.seq < lastSeq
          : at == 0 && message.seq != run.first.seq - 1;
      // Someone reacted to a message far above what is loaded. Adding it would
      // leave a hole. It arrives up to date when history gets there.
      if (isOlderThanRun) return;
      run.insert(at, message);
    }
    unawaited(_local.put('message/${message.id}', message.toJson()));
  }

  void _acknowledge(Conversation chat) {
    final mine = chat.member(meId);
    if (mine == null || mine.deliveredSeq >= chat.lastSeq) return;
    _sendFrame(ClientFrame.delivered(chat.id, chat.lastSeq));
    _putConversation(_withReceipt(chat, meId, delivered: chat.lastSeq));
  }

  static Conversation _withReceipt(
    Conversation chat,
    String userId, {
    int read = 0,
    int delivered = 0,
  }) => chat.copyWith(
    members: [
      for (final member in chat.members)
        member.userId == userId
            ? member.advance(read: read, delivered: delivered)
            : member,
    ],
  );

  void _putConversation(Conversation chat) {
    _conversations[chat.id] = chat;
    unawaited(_local.put('conversation/${chat.id}', chat.toJson()));
  }

  void _putUser(User user) {
    _users[user.id] = user;
    unawaited(_local.put('user/${user.id}', user.toJson()));
  }

  void _forget(String conversationId) {
    _conversations.remove(conversationId);
    _reachedStart.remove(conversationId);
    drafts.remove(conversationId);
    unawaited(_local.remove('conversation/$conversationId'));
    for (final message in _messages.remove(conversationId) ?? <Message>[]) {
      unawaited(_local.remove('message/${message.id}'));
    }
    for (final item in outgoing(conversationId)) {
      _dropOutgoing(item.id);
    }
  }

  void _startTyping(String conversationId, String userId) {
    final people = _typing[conversationId] ??= {};
    people[userId]?.cancel();
    people[userId] = Timer(_typingLasts, () {
      _stopTyping(conversationId, userId);
      notifyListeners();
    });
  }

  void _stopTyping(String conversationId, String userId) =>
      _typing[conversationId]?.remove(userId)?.cancel();

  static Future<void> _ignoreFailure(Future<void> request) async {
    try {
      await request;
    } on Exception catch (error) {
      debugPrint('Ignored: $error');
    }
  }

  // Offline cache ------------------------------------------------------------

  void _restore() {
    for (final json in _local.all('user/')) {
      final user = User.fromJson(json);
      _users[user.id] = user;
    }
    for (final json in _local.all('conversation/')) {
      final chat = Conversation.fromJson(json);
      _conversations[chat.id] = chat;
    }
    for (final json in _local.all('message/')) {
      final message = Message.fromJson(json);
      if (!_conversations.containsKey(message.conversationId)) continue;
      (_messages[message.conversationId] ??= []).add(message);
    }
    for (final run in _messages.values) {
      run.sort((a, b) => a.seq.compareTo(b.seq));
      final extra = run.length - _keptPerConversation;
      if (extra <= 0) continue;
      for (final message in run.take(extra)) {
        unawaited(_local.remove('message/${message.id}'));
      }
      run.removeRange(0, extra);
    }
    _outbox
      ..addAll(_local.all('outgoing/').map(OutgoingMessage.fromJson))
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _cursor = _local.get('cursor')?.read<int>('value') ?? 0;
  }

  /// Removes this account's data from the device.
  Future<void> wipe() => _local.clear();

  @override
  void dispose() {
    _isDisposed = true;
    reconnectNow(); // Ends the wait, so the loop can notice and stop.
    _flushAgain?.cancel();
    for (final people in _typing.values) {
      for (final timer in people.values) {
        timer.cancel();
      }
    }
    unawaited(_channel?.sink.close());
    super.dispose();
  }
}

extension FirstWhereOrNull<T> on List<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final item in this) {
      if (test(item)) return item;
    }
    return null;
  }

  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) return this[i];
    }
    return null;
  }
}
