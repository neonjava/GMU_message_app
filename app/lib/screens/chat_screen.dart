import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../data/outgoing_message.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/arrive.dart';
import '../widgets/avatar.dart';
import '../widgets/busy_button.dart';
import '../widgets/composer.dart';
import '../widgets/dialogs.dart';
import '../widgets/emoji_burst.dart';
import '../widgets/glass.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_menu.dart';
import '../widgets/motion.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/time_text.dart';
import '../widgets/typing_dots.dart';
import '../widgets/wallpaper.dart';
import 'group_screen.dart';
import 'person_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.chatId, {super.key, this.messageId});

  final String chatId;

  /// A message to scroll to after opening, from a search result.
  final String? messageId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _scroll = ScrollController();
  final _targetKey = GlobalKey();
  Message? _replyingTo;
  Message? _editing;
  String? _targetId;
  String? _highlightedId;
  Timer? _highlightTimer;
  var _isFarUp = false;

  /// Rows that came in after this moment spring into place.
  final _openedAt = DateTime.now();

  /// Position of the first message that was unread when the chat was opened.
  int? _firstUnread;

  @override
  void initState() {
    super.initState();
    final store = context.read<ChatStore>();
    final chat = store.conversation(widget.chatId);
    if (chat != null && chat.unread > 0) {
      _firstUnread = chat.member(store.meId)!.readSeq + 1;
    }
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (store.messages(widget.chatId).length < Limits.pageSize) {
        await store.loadOlder(widget.chatId);
      }
      if (widget.messageId case final id? when mounted) await _jumpTo(id);
    });
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// The list is upside down: its end is the oldest message.
  void _onScroll() {
    final isFarUp = _scroll.position.pixels > 480;
    if (isFarUp != _isFarUp) setState(() => _isFarUp = isFarUp);
    if (_scroll.position.extentAfter < 600) {
      unawaited(context.read<ChatStore>().loadOlder(widget.chatId));
    }
  }

  void _toNewest() {
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// Scrolls to a message, loading history first if needed.
  Future<void> _jumpTo(String messageId) async {
    final store = context.read<ChatStore>();
    while (store.message(widget.chatId, messageId) == null) {
      final before = store.messages(widget.chatId).length;
      await store.loadOlder(widget.chatId);
      if (!mounted) return;
      if (store.messages(widget.chatId).length == before) return;
    }
    setState(() => _targetId = messageId);
    // Rows above the screen are not built yet, so their position is unknown.
    // Move up a screen at a time until the target exists.
    for (var i = 0; i < 400; i++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final target = _targetKey.currentContext;
      if (target != null && target.mounted) {
        await Scrollable.ensureVisible(
          target,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
        );
        break;
      }
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) break;
      _scroll.jumpTo(
        (position.pixels + position.viewportDimension * 0.9).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
    }
    if (!mounted) return;
    setState(() => _highlightedId = messageId);
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _highlightedId = null);
    });
  }

  void _stopComposing() => setState(() {
    _replyingTo = null;
    _editing = null;
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ChatStore>();
    final chat = store.conversation(widget.chatId);
    if (chat == null) {
      return const GlassPage(
        body: EmptyState(
          icon: CupertinoIcons.person_2,
          title: 'You are no longer in this group',
          body: 'Its messages were removed from this device.',
        ),
      );
    }
    if (chat.unread > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Not while the app is in the background: nobody is reading then.
        final state = WidgetsBinding.instance.lifecycleState;
        final isVisible = state == null || state == AppLifecycleState.resumed;
        if (mounted && isVisible) store.markRead(widget.chatId);
      });
    }
    final media = MediaQuery.of(context);
    final page = Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      // The footer moves up with the keyboard by itself. That way messages
      // stay visible behind the glass, and the list knows how much is covered.
      resizeToAvoidBottomInset: false,
      appBar: GlassHeader(middle: _title(context, store, chat)),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: max(media.viewInsets.bottom, media.viewPadding.bottom),
        ),
        child: _footer(store, chat),
      ),
      body: Builder(
        builder: (context) => Stack(
          children: [
            EdgeFade(child: _timeline(context, store, chat)),
            Positioned(
              right: 14,
              bottom: MediaQuery.paddingOf(context).bottom + 6,
              child: AnimatedScale(
                scale: _isFarUp ? 1 : 0,
                duration: const Duration(milliseconds: 280),
                curve: _isFarUp ? springy : Curves.easeInCubic,
                child: GlassButton(
                  label: 'Go to the latest message',
                  icon: CupertinoIcons.chevron_down,
                  onPressed: _isFarUp ? _toNewest : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // Beside the chat list, the wallpaper is already there.
    return (ModalRoute.of(context)?.isFirst ?? false)
        ? page
        : Wallpaper(child: page);
  }

  Widget _title(BuildContext context, ChatStore store, Conversation chat) {
    final other = chat.isDirect ? store.other(chat) : null;
    final isTyping = store.typingIn(chat.id).isNotEmpty;
    final String subtitle;
    if (isTyping) {
      subtitle = 'Typing';
    } else if (other == null) {
      subtitle = chat.members.length == 1
          ? '1 person'
          : '${chat.members.length} people';
    } else if (other.isDeleted || store.isBlocked(other.id)) {
      subtitle = '';
    } else {
      subtitle = store.isOnline(other.id)
          ? 'Online'
          : lastSeen(context, other.lastSeenAt);
    }
    return Glass(
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => openPage<void>(
          context,
          other == null
              ? GroupScreen(chat.id)
              : PersonScreen(other, heroId: chat.id),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 20, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AvatarHero(
                id: isWide(context) ? null : chat.id,
                child: ChatAvatar(chat, store: store, size: 40),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.15,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.titleOf(chat),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(height: 1.2),
                      ),
                      if (subtitle.isNotEmpty)
                        TextSwitcher(
                          subtitle,
                          style: context.text.labelSmall?.copyWith(
                            height: 1.25,
                            color: isTyping ? context.palette.accent : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _timeline(BuildContext context, ChatStore store, Conversation chat) {
    final messages = store.messages(chat.id);
    final waiting = store.outgoing(chat.id);
    final hasOlder = store.hasOlder(chat.id);
    final total = messages.length + waiting.length;
    if (total == 0 && !hasOlder) {
      return EmptyState(
        icon: CupertinoIcons.chat_bubble,
        title: 'Nothing here yet',
        body: chat.isDirect
            ? '${store.titleOf(chat)} sees this chat once you send a message.'
            : 'Send the first message.',
      );
    }
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding:
          const EdgeInsets.fromLTRB(14, 8, 14, 6) +
          MediaQuery.paddingOf(context),
      itemCount: total + (hasOlder ? 1 : 0),
      // Lets a row keep its place when messages arrive or finish sending.
      findChildIndexCallback: (key) {
        final id = (key as ValueKey<String>).value;
        final sent = messages.indexWhere((message) => message.id == id);
        if (sent >= 0) return total - 1 - sent;
        final index = waiting.indexWhere((item) => item.id == id);
        return index < 0 ? null : waiting.length - 1 - index;
      },
      itemBuilder: (context, index) {
        final at = total - 1 - index;
        if (at < 0) {
          return const Padding(
            key: ValueKey('loading'),
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (at >= messages.length) {
          return _outgoingRow(store, chat, waiting, at - messages.length);
        }
        return _messageRow(store, chat, messages, at, waiting);
      },
    );
  }

  static const _runGap = Duration(minutes: 5);

  Widget _messageRow(
    ChatStore store,
    Conversation chat,
    List<Message> messages,
    int at,
    List<OutgoingMessage> waiting,
  ) {
    final message = messages[at];
    final previous = at == 0 ? null : messages[at - 1];
    final next = at + 1 < messages.length ? messages[at + 1] : null;
    final startsDay =
        previous == null ||
        dayName(previous.createdAt) != dayName(message.createdAt);
    final isFirstUnread = message.seq == _firstUnread;

    bool sameRun(Message a, Message b) =>
        a.senderId == b.senderId &&
        a.kind != MessageKind.system &&
        b.kind != MessageKind.system &&
        b.createdAt.difference(a.createdAt) < _runGap;

    final row = message.kind == MessageKind.system
        ? _Note(message.text)
        : MessageBubble(
            key: message.id == _targetId ? _targetKey : null,
            store: store,
            chat: chat,
            message: message,
            startsRun:
                startsDay || isFirstUnread || !sameRun(previous, message),
            endsRun: next == null || !sameRun(message, next),
            isHighlighted: message.id == _highlightedId,
            onActions: (place) => _showActions(store, chat, message, place),
            onReply: () => _reply(message),
            onLove: (at) => _react(store, message, _love, at),
            onQuoteTap: _jumpTo,
          );
    return Column(
      key: ValueKey(message.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (startsDay) _DayMarker(dayName(message.createdAt)),
        if (isFirstUnread) const _UnreadMarker(),
        _arriving(row, message.createdAt, message.senderId == store.meId),
      ],
    );
  }

  /// The key lets a message keep moving when it turns from waiting into sent.
  Widget _arriving(Widget row, DateTime createdAt, bool isMine) => Arrive(
    key: const ValueKey('arrive'),
    isNew: createdAt.isAfter(_openedAt),
    fromRight: isMine,
    child: row,
  );

  Widget _outgoingRow(
    ChatStore store,
    Conversation chat,
    List<OutgoingMessage> waiting,
    int at,
  ) {
    final item = waiting[at];
    final row = MessageBubble.outgoing(
      store: store,
      chat: chat,
      outgoing: item,
      startsRun: at == 0,
      endsRun: at == waiting.length - 1,
      onActions: (_) => _showOutgoingActions(store, item),
      onQuoteTap: _jumpTo,
    );
    return Column(
      key: ValueKey(item.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_arriving(row, item.createdAt, true)],
    );
  }

  Widget _footer(ChatStore store, Conversation chat) {
    if (chat.isDirect) {
      final other = store.other(chat);
      if (other.isDeleted) return const _Note('This account was deleted');
      if (store.isBlocked(other.id)) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Note('You blocked ${other.displayName}'),
            BusyButton(
              label: 'Unblock',
              look: ButtonLook.outlined,
              isCompact: true,
              onPressed: () => attempt(
                context,
                () => store.setBlocked(other.id, blocked: false),
              ),
            ),
            const SizedBox(height: 14),
          ],
        );
      }
    }
    final typing = store.typingIn(chat.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: typing.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      if (!chat.isDirect)
                        for (final user in typing.take(3))
                          PersonAvatar(user, size: 32),
                      TypingDots(
                        label:
                            '${typing.map((user) => user.displayName).join(', ')}'
                            ' typing',
                      ),
                    ],
                  ),
                ),
        ),
        Composer(
          key: ValueKey(chat.id),
          store: store,
          chatId: chat.id,
          replyingTo: _replyingTo,
          editing: _editing,
          onDone: _stopComposing,
          onSent: _onSent,
        ),
      ],
    );
  }

  // Actions ------------------------------------------------------------------

  static const _love = '❤️';

  void _react(ChatStore store, Message message, String emoji, Offset at) {
    if (message.reactions[store.meId] != emoji) burstEmoji(context, emoji, at);
    unawaited(attempt(context, () => store.react(message, emoji)));
  }

  /// A message that is nothing but an emoji goes off like a small firework.
  void _onSent(String text) {
    _toNewest();
    if (!MessageBubble.isJustEmoji(text)) return;
    final screen = MediaQuery.sizeOf(context);
    burstEmoji(
      context,
      text.characters.first,
      Offset(screen.width - 60, screen.height * 0.72),
    );
  }

  void _reply(Message message) => setState(() {
    _editing = null;
    _replyingTo = message;
  });

  void _showActions(
    ChatStore store,
    Conversation chat,
    Message message,
    Rect place,
  ) {
    final isMine = message.senderId == store.meId;
    final isManager = chat.member(store.meId)?.canManage ?? false;
    final canEdit =
        isMine &&
        DateTime.now().difference(message.createdAt) < Limits.editWindow;
    final readers = [
      for (final member in chat.members)
        if (member.userId != store.meId && member.readSeq >= message.seq)
          store.user(member.userId).displayName,
    ];
    unawaited(
      Navigator.of(context).push(
        MessageMenu(
          place: place,
          isMine: isMine,
          bubble: MessageBubble(
            store: store,
            chat: chat,
            message: message,
            startsRun: false,
            isPreview: true,
          ),
          selected: message.reactions[store.meId],
          onReact: (emoji) => _react(store, message, emoji, place.center),
          items: [
            MenuItem(CupertinoIcons.reply, 'Reply', () => _reply(message)),
            if (message.text.isNotEmpty)
              MenuItem(
                CupertinoIcons.doc_on_doc,
                'Copy',
                () => unawaited(
                  Clipboard.setData(ClipboardData(text: message.text)),
                ),
              ),
            if (canEdit)
              MenuItem(
                CupertinoIcons.pencil,
                'Edit',
                () => setState(() {
                  _replyingTo = null;
                  _editing = message;
                }),
              ),
            if (isMine || (isManager && !chat.isDirect))
              MenuItem(
                CupertinoIcons.trash,
                'Delete for everyone',
                () => _delete(store, message),
                isDestructive: true,
              ),
          ],
          footnote: !isMine || chat.isDirect
              ? null
              : readers.isEmpty
              ? 'Nobody has read this yet'
              : 'Read by ${readers.join(', ')}',
        ),
      ),
    );
  }

  Future<void> _delete(ChatStore store, Message message) async {
    final isSure = await confirm(
      context,
      title: 'Delete this message?',
      body: 'It is removed for everyone in the chat. This cannot be undone.',
      action: 'Delete',
    );
    if (isSure && mounted) {
      await attempt(context, () => store.delete(message));
    }
  }

  void _showOutgoingActions(ChatStore store, OutgoingMessage item) {
    if (item.problem == null) return;
    showGlassMenu(context, [
      MenuItem(
        CupertinoIcons.arrow_clockwise,
        'Try again',
        () => store.retry(item),
      ),
      MenuItem(
        CupertinoIcons.trash,
        'Discard message',
        () => store.discard(item),
        isDestructive: true,
      ),
    ]);
  }
}

/// Small centred text: joins, renames and other events.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: context.text.bodySmall,
    ),
  );
}

class _DayMarker extends StatelessWidget {
  const _DayMarker(this.day);

  final String day;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(
      day,
      textAlign: TextAlign.center,
      style: context.text.labelMedium?.copyWith(color: context.palette.inkSoft),
    ),
  );
}

class _UnreadMarker extends StatelessWidget {
  const _UnreadMarker();

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Container(
        height: 1.5,
        color: context.palette.accent.withValues(alpha: 0.35),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Row(
        children: [
          line,
          // Not Flexible, which would shorten the lines. The limit matters
          // only for very large text.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.7,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'New messages',
                style: context.text.labelMedium?.copyWith(
                  color: context.palette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}
