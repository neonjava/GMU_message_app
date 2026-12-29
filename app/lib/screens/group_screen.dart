import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import '../widgets/busy_button.dart';
import '../widgets/dialogs.dart';
import '../widgets/glass.dart';
import '../widgets/motion.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/people_picker.dart';
import 'group_form.dart';
import 'new_chat_screen.dart';
import 'person_screen.dart';

class GroupScreen extends StatelessWidget {
  const GroupScreen(this.chatId, {super.key});

  final String chatId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ChatStore>();
    final chat = store.conversation(chatId);
    // Left or removed while this page was open.
    if (chat == null) return const GlassPage(body: SizedBox.expand());
    final me = chat.member(store.meId)!;
    final members = [...chat.members]
      ..sort((a, b) {
        final byRole = a.role.index.compareTo(b.role.index);
        if (byRole != 0) return byRole;
        return store
            .user(a.userId)
            .displayName
            .compareTo(store.user(b.userId).displayName);
      });
    return GlassPage(
      actions: [
        if (me.canManage)
          GlassButton(
            label: 'Edit group',
            icon: CupertinoIcons.pencil,
            onPressed: () => openPage<void>(
              context,
              GroupForm(
                heading: 'Edit group',
                button: 'Save changes',
                title: chat.title,
                topic: chat.topic,
                isOpen: chat.isOpen,
                onSubmit: (title, topic, isOpen) async {
                  final navigator = Navigator.of(context);
                  await store.api.updateGroup(
                    chatId,
                    title: title,
                    topic: topic,
                    isOpen: isOpen,
                  );
                  navigator.pop();
                },
              ),
            ),
          ),
      ],
      body: PageBody(
        children: [
          Column(
            children: [
              AvatarHero(
                id: isWide(context) ? null : chat.id,
                child: GroupAvatar(id: chat.id, title: chat.title, size: 104),
              ),
              const SizedBox(height: 14),
              Text(
                chat.title,
                textAlign: TextAlign.center,
                style: context.text.headlineMedium,
              ),
              if (chat.topic.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  chat.topic,
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium,
                ),
              ],
              const SizedBox(height: 6),
              Text(
                chat.isOpen ? 'Anyone can join' : 'Private group',
                style: context.text.bodySmall,
              ),
              const SizedBox(height: 22),
            ],
          ),
          Panel(
            children: [
              if (me.canManage)
                SettingsRow(
                  icon: CupertinoIcons.person_add_solid,
                  colour: context.palette.accent,
                  label: 'Add people',
                  onTap: () => openPage<void>(
                    context,
                    _AddPeople(
                      chatId: chatId,
                      exclude: {for (final m in chat.members) m.userId},
                    ),
                  ),
                ),
              for (final member in members)
                _MemberRow(chat: chat, member: member, me: me, store: store),
            ],
          ),
          const SizedBox(height: 16),
          BusyButton(
            label: 'Leave group',
            look: ButtonLook.outlined,
            onPressed: () => _leave(context, store),
          ),
        ],
      ),
    );
  }

  Future<void> _leave(BuildContext context, ChatStore store) async {
    final navigator = Navigator.of(context);
    final open = context.read<OpenChat>();
    final isSure = await confirm(
      context,
      title: 'Leave this group?',
      body: 'Its messages are removed from this device.',
      action: 'Leave group',
    );
    if (!isSure || !context.mounted) return;
    if (await attempt(context, () => store.leave(chatId))) {
      navigator.popUntil((route) => route.isFirst);
      open.value = null;
    }
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.chat,
    required this.member,
    required this.me,
    required this.store,
  });

  final Conversation chat;
  final Member member;
  final Member me;
  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final user = store.user(member.userId);
    final isMe = member.userId == me.userId;
    final isOwner = me.role == MemberRole.owner;
    final canRemove =
        !isMe &&
        member.role != MemberRole.owner &&
        (isOwner || (me.canManage && member.role == MemberRole.member));
    return PersonTile(
      user,
      onTap: isMe ? null : () => openPage<void>(context, PersonScreen(user)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isMe)
            Text('You', style: context.text.bodySmall)
          else if (member.role != MemberRole.member)
            Text(
              member.role == MemberRole.owner ? 'Owner' : 'Admin',
              style: context.text.bodySmall,
            ),
          if (canRemove)
            IconButton(
              tooltip: 'Manage ${user.displayName}',
              icon: const Icon(CupertinoIcons.ellipsis, size: 20),
              onPressed: () => showGlassMenu(context, [
                if (isOwner)
                  MenuItem(
                    CupertinoIcons.star,
                    member.canManage ? 'Remove as admin' : 'Make admin',
                    () => attempt(
                      context,
                      () => store.api.setRole(
                        chat.id,
                        user.id,
                        member.canManage ? MemberRole.member : MemberRole.admin,
                      ),
                    ),
                  ),
                MenuItem(
                  CupertinoIcons.person_badge_minus,
                  'Remove from group',
                  () => unawaited(_remove(context, user)),
                  isDestructive: true,
                ),
              ]),
            ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, User user) async {
    final isSure = await confirm(
      context,
      title: 'Remove ${user.displayName}?',
      body: 'They can no longer read or write in this group.',
      action: 'Remove',
    );
    if (isSure && context.mounted) {
      await attempt(context, () => store.api.removeMember(chat.id, user.id));
    }
  }
}

class _AddPeople extends StatefulWidget {
  const _AddPeople({required this.chatId, required this.exclude});

  final String chatId;
  final Set<String> exclude;

  @override
  State<_AddPeople> createState() => _AddPeopleState();
}

class _AddPeopleState extends State<_AddPeople> {
  final _chosen = <String, User>{};

  Future<void> _add() async {
    final navigator = Navigator.of(context);
    final worked = await attempt(
      context,
      () => context.read<ChatStore>().api.addMembers(widget.chatId, [
        ..._chosen.keys,
      ]),
    );
    if (worked) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Add people',
    bottom: _chosen.isEmpty
        ? null
        : BusyButton(label: 'Add ${_chosen.length}', onPressed: _add),
    body: SelectablePeople(
      chosen: _chosen,
      exclude: widget.exclude,
      onChanged: () => setState(() {}),
    ),
  );
}
