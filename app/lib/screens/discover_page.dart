import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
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
import 'new_chat_screen.dart';

/// Open groups: communities, announcements, anything anyone can walk into.
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  var _query = '';
  late Future<List<OpenGroup>> _groups = _load();

  Future<List<OpenGroup>> _load() =>
      context.read<ChatStore>().api.openGroups(_query);

  void _reload() => setState(() => _groups = _load());

  Future<void> _join(OpenGroup group) async {
    final worked = await attempt(
      context,
      () => context.read<ChatStore>().join(group.id),
    );
    if (!mounted) return;
    if (worked) openChat(context, group.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) => MainPage(
    title: 'Discover',
    actions: [
      GlassButton(
        label: 'New open group',
        icon: CupertinoIcons.plus,
        onPressed: () =>
            openPage<void>(context, const NewGroupDetails([], isOpen: true)),
      ),
    ],
    children: [
      SearchField(
        hint: 'Find a group',
        onSearch: (query) {
          _query = query;
          _reload();
        },
      ),
      FutureBuilder(
        future: _groups,
        builder: (context, snapshot) {
          if (snapshot.error case final error?) {
            return EmptyState(
              icon: CupertinoIcons.wifi_slash,
              title: 'Groups did not load',
              body: describeError(error),
              action: OutlinedButton(
                onPressed: _reload,
                child: const Text('Try again'),
              ),
            );
          }
          final groups = snapshot.data;
          if (groups == null) {
            return const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (groups.isEmpty) {
            return EmptyState(
              icon: CupertinoIcons.compass,
              title: _query.isEmpty ? 'No open groups yet' : 'No match',
              body: _query.isEmpty
                  ? 'Start one, and it shows up here for everyone.'
                  : 'Try another word, or start the group yourself.',
            );
          }
          return Column(
            spacing: 12,
            children: [
              for (final (i, group) in groups.indexed)
                Entrance(
                  key: ValueKey(group.id),
                  order: i,
                  child: _GroupCard(group, onJoin: () => _join(group)),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _GroupCard extends StatelessWidget {
  const _GroupCard(this.group, {required this.onJoin});

  final OpenGroup group;
  final Future<void> Function() onJoin;

  @override
  Widget build(BuildContext context) {
    // Also counts a group joined a moment ago, before the list reloads.
    final isMember = context.select<ChatStore, bool>(
      (store) => store.conversation(group.id) != null,
    );
    return Panel(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            GroupAvatar(id: group.id, title: group.title),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.title, style: context.text.titleMedium),
                  Text(
                    group.memberCount == 1
                        ? '1 person'
                        : '${group.memberCount} people',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isMember)
              BusyButton(
                label: 'Open',
                look: ButtonLook.outlined,
                isCompact: true,
                onPressed: () async => openChat(context, group.id),
              )
            else
              BusyButton(label: 'Join', isCompact: true, onPressed: onJoin),
          ],
        ),
        if (group.topic.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(group.topic, style: context.text.bodyMedium),
        ],
      ],
    );
  }
}
