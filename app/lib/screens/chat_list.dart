import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../data/session.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/ticks.dart';
import '../widgets/time_text.dart';
import 'new_chat_screen.dart';

class ChatList extends StatelessWidget {
  const ChatList({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ChatStore>();
    final chats = store.conversations;
    final openId = isWide(context) ? context.watch<OpenChat>().value?.id : null;
    return MainPage(
      title: 'Chats',
      actions: [
        GlassButton(
          label: 'New chat',
          icon: CupertinoIcons.square_pencil,
          onPressed: () => openPage<void>(context, const NewChatScreen()),
        ),
      ],
      children: [
        const _StatusLine(),
        _OnlineNow(store),
        if (chats.isEmpty) _empty(store),
        for (final (i, chat) in chats.indexed)
          GlideToIndex(
            key: ValueKey(chat.id),
            index: i,
            child: Entrance(
              order: i,
              child: _ChatRow(chat, store: store, isOpen: chat.id == openId),
            ),
          ),
      ],
    );
  }

  Widget _empty(ChatStore store) => store.isReady
      ? const EmptyState(
          icon: CupertinoIcons.hand_raised,
          title: 'Say hello to someone',
          body:
              'Start a new chat, or look under Discover for groups anyone '
              'can join.',
        )
      : store.status == ConnectionStatus.offline
      ? const EmptyState(
          icon: CupertinoIcons.wifi_slash,
          title: 'Cannot reach the server',
          body: 'Your chats load as soon as the connection is back.',
        )
      : const Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        );
}

/// The people you can expect a quick answer from. Hidden when nobody is.
class _OnlineNow extends StatelessWidget {
  const _OnlineNow(this.store);

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    // Those with the latest conversation first, then everybody else.
    final people = {
      for (final chat in store.conversations)
        if (chat.isDirect) store.other(chat),
      ...store.contacts,
    }.where((user) => store.isOnline(user.id) && !store.isBlocked(user.id));
    if (people.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassPanel(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              for (final user in people)
                InkWell(
                  customBorder: smooth(18),
                  onTap: () => messagePerson(context, user),
                  child: SizedBox(
                    width: 76,
                    child: Column(
                      children: [
                        PersonAvatar(user, size: 54, isOnline: true),
                        const SizedBox(height: 6),
                        Text(
                          user.displayName.split(' ').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelMedium,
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
}

/// Says why things may be out of date. Hidden while all is well.
class _StatusLine extends StatelessWidget {
  const _StatusLine();

  @override
  Widget build(BuildContext context) {
    final status = context.select<ChatStore, ConnectionStatus>((s) => s.status);
    final isDemo = context.select<Session, bool>((s) => s.isDemo);
    final text = switch (status) {
      ConnectionStatus.offline =>
        'Offline. New messages are sent when you are back',
      ConnectionStatus.connecting => 'Connecting',
      ConnectionStatus.online when isDemo =>
        'Demo: these people are scripted and nothing leaves this device',
      ConnectionStatus.online => null,
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
              child: SizedBox(
                width: double.infinity,
                child: Text(text, style: context.text.bodySmall),
              ),
            ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow(this.chat, {required this.store, required this.isOpen});

  final Conversation chat;
  final ChatStore store;
  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final last = chat.lastMessage;
    final isUnread = chat.unread > 0;
    return PressScale(
      to: 0.975,
      child: Material(
        color: isOpen ? p.raised : Colors.transparent,
        shape: smooth(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openChat(context, chat.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                AvatarHero(
                  // Beside an open chat, both are on the same page.
                  id: isWide(context) ? null : chat.id,
                  child: ChatAvatar(chat, store: store, size: 56),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              store.titleOf(chat),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (last != null)
                            Text(
                              listTime(context, last.createdAt),
                              style: context.text.labelSmall?.copyWith(
                                color: isUnread ? p.accent : p.inkSoft,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(child: _preview(context, last)),
                          if (isUnread) const SizedBox(width: 8),
                          PopSwitcher(
                            child: isUnread
                                ? _UnreadCount(
                                    chat.unread,
                                    key: ValueKey(chat.unread),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(BuildContext context, Message? last) {
    final p = context.palette;
    final style = context.text.bodyMedium!.copyWith(
      fontSize: 14,
      color: chat.unread > 0 ? p.ink : p.inkSoft,
      fontWeight: chat.unread > 0 ? FontWeight.w500 : FontWeight.w400,
    );
    final typing = store.typingIn(chat.id);
    if (typing.isNotEmpty) {
      return Text(
        chat.isDirect ? 'Typing' : '${typing.first.displayName} is typing',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(color: p.accent, fontWeight: FontWeight.w500),
      );
    }
    final waiting = store.outgoing(chat.id).lastOrNull;
    final draft = store.drafts[chat.id];
    final String text;
    Widget? ticks;
    if (draft != null && draft.isNotEmpty) {
      text = 'Draft: $draft';
    } else if (waiting != null) {
      text = waiting.text.isEmpty ? 'Photo' : waiting.text;
      ticks = Ticks(waiting.problem == null ? Tick.waiting : Tick.failed);
    } else if (last == null) {
      text = 'No messages yet';
    } else {
      final body = summaryOf(last);
      if (last.senderId == store.meId && last.kind != MessageKind.system) {
        ticks = Ticks(tickFor(last, chat, store.meId));
        text = body;
      } else if (chat.isDirect || last.kind == MessageKind.system) {
        text = body;
      } else {
        text = '${store.user(last.senderId).displayName}: $body';
      }
    }
    return Row(
      children: [
        if (ticks != null) ...[ticks, const SizedBox(width: 4)],
        Expanded(
          child: Text(
            text.replaceAll('\n', ' '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}

/// One line standing in for a message, in lists and quotes.
String summaryOf(Message message) {
  if (message.isDeleted) return 'Message deleted';
  if (message.kind == MessageKind.image && message.text.isEmpty) return 'Photo';
  return message.text;
}

class _UnreadCount extends StatelessWidget {
  const _UnreadCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 24),
    height: 24,
    padding: const EdgeInsets.symmetric(horizontal: 7),
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      color: context.palette.accent,
      shape: const StadiumBorder(),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      semanticsLabel: '$count unread',
      style: context.text.labelMedium?.copyWith(
        height: 1.1,
        color: context.palette.onAccent,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
