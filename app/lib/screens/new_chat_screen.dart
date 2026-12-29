import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/people_picker.dart';
import 'group_form.dart';

class NewChatScreen extends StatelessWidget {
  const NewChatScreen({super.key});

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'New chat',
    body: PeoplePicker(
      header: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Panel(
          children: [
            SettingsRow(
              icon: CupertinoIcons.person_2_fill,
              colour: context.palette.accent,
              label: 'New group',
              onTap: () => openPage<void>(context, const NewGroupScreen()),
            ),
          ],
        ),
      ),
      itemBuilder: (context, user) =>
          PersonTile(user, onTap: () => messagePerson(context, user)),
    ),
  );
}

/// Step one: who. Step two, [NewGroupDetails]: what it is called.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _chosen = <String, User>{};

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Add people',
    bottom: FilledButton(
      onPressed: () =>
          openPage<void>(context, NewGroupDetails([..._chosen.values])),
      child: Text(_chosen.isEmpty ? 'Skip for now' : 'Next'),
    ),
    body: SelectablePeople(chosen: _chosen, onChanged: () => setState(() {})),
  );
}

/// The picker with a checkbox per person.
class SelectablePeople extends StatelessWidget {
  const SelectablePeople({
    super.key,
    required this.chosen,
    required this.onChanged,
    this.exclude = const {},
  });

  final Map<String, User> chosen;
  final VoidCallback onChanged;
  final Set<String> exclude;

  void _toggle(User user) {
    if (chosen.remove(user.id) == null) chosen[user.id] = user;
    onChanged();
  }

  @override
  Widget build(BuildContext context) => PeoplePicker(
    exclude: exclude,
    header: chosen.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final user in chosen.values)
                  InputChip(
                    label: Text(user.displayName),
                    backgroundColor: context.palette.well,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onDeleted: () => _toggle(user),
                  ),
              ],
            ),
          ),
    itemBuilder: (context, user) {
      final isChosen = chosen.containsKey(user.id);
      return MergeSemantics(
        child: Semantics(
          checked: isChosen,
          child: PersonTile(
            user,
            onTap: () => _toggle(user),
            trailing: Icon(
              isChosen
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.circle,
              size: 26,
              color: isChosen
                  ? context.palette.accent
                  : context.palette.inkSoft.withValues(alpha: 0.6),
            ),
          ),
        ),
      );
    },
  );
}

class NewGroupDetails extends StatelessWidget {
  const NewGroupDetails(this.members, {super.key, this.isOpen = false});

  final List<User> members;
  final bool isOpen;

  @override
  Widget build(BuildContext context) => GroupForm(
    heading: 'New group',
    button: 'Create group',
    isOpen: isOpen,
    onSubmit: (title, topic, isOpen) async {
      final chat = await context.read<ChatStore>().createGroup(
        title: title,
        topic: topic,
        isOpen: isOpen,
        members: members,
      );
      if (context.mounted) openChat(context, chat.id);
    },
  );
}
