import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/chat_store.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import '../widgets/pages.dart';
import '../widgets/panels.dart';
import '../widgets/people_picker.dart';
import '../widgets/time_text.dart';

/// Looks through every message you can see.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  var _query = '';
  Future<List<Message>>? _results;

  void _search(String query) {
    if (query == _query) return;
    setState(() {
      _query = query;
      _results = query.length < 2
          ? null
          : context.read<ChatStore>().api.searchMessages(query);
    });
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Search',
    body: PageBody(
      children: [
        SearchField(
          hint: 'A word or phrase from your messages',
          autofocus: true,
          onSearch: _search,
        ),
        if (_results != null)
          FutureBuilder(
            future: _results,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.error case final error?) {
                return EmptyState(
                  icon: CupertinoIcons.wifi_slash,
                  title: 'Search did not work',
                  body: describeError(error),
                );
              }
              final found = snapshot.data!;
              if (found.isEmpty) {
                return EmptyState(
                  icon: CupertinoIcons.search,
                  title: 'No messages found',
                  body: 'Nothing in your chats contains "$_query".',
                );
              }
              return Panel(
                children: [
                  for (final message in found) _Result(message, _query),
                ],
              );
            },
          ),
      ],
    ),
  );
}

class _Result extends StatelessWidget {
  const _Result(this.message, this.query);

  final Message message;
  final String query;

  @override
  Widget build(BuildContext context) {
    final store = context.read<ChatStore>();
    final chat = store.conversation(message.conversationId);
    if (chat == null) return const SizedBox.shrink();
    final sender = message.senderId == store.meId
        ? 'You'
        : store.user(message.senderId).displayName;
    return ListTile(
      onTap: () => openChat(context, chat.id, messageId: message.id),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: ChatAvatar(chat, store: store, size: 46),
      title: Text(store.titleOf(chat)),
      subtitle: Text.rich(
        TextSpan(text: '$sender: ', children: _marked(context)),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        listTime(context, message.createdAt),
        style: context.text.labelSmall,
      ),
    );
  }

  /// The message with the searched words marked, starting shortly before the
  /// first match so that it is not cut off.
  List<TextSpan> _marked(BuildContext context) {
    final text = message.text.replaceAll('\n', ' ');
    final at = text.toLowerCase().indexOf(query.toLowerCase());
    if (at < 0) return [TextSpan(text: text)];
    final start = at > 30 ? text.indexOf(' ', at - 24) + 1 : 0;
    final from = start > at ? at : start;
    return [
      TextSpan(text: '${from > 0 ? '… ' : ''}${text.substring(from, at)}'),
      TextSpan(
        text: text.substring(at, at + query.length),
        style: TextStyle(
          color: context.palette.ink,
          backgroundColor: context.palette.accent.withValues(alpha: 0.22),
        ),
      ),
      TextSpan(text: text.substring(at + query.length)),
    ];
  }
}
