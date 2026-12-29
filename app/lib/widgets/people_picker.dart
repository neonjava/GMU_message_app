import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/api_client.dart';
import '../data/chat_store.dart';
import '../theme/app_theme.dart';
import 'avatar.dart';
import 'pages.dart';
import 'panels.dart';

/// Calls [onSearch] once typing pauses, not on every letter.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onSearch,
    this.autofocus = false,
  });

  final String hint;
  final ValueChanged<String> onSearch;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField>
    with AutomaticKeepAliveClientMixin {
  Timer? _pause;

  // Keeps what was typed while the field is scrolled out of view.
  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        autofocus: widget.autofocus,
        autocorrect: false,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: const Icon(CupertinoIcons.search, size: 21),
        ),
        onChanged: (text) {
          _pause?.cancel();
          _pause = Timer(
            const Duration(milliseconds: 300),
            () => widget.onSearch(text.trim()),
          );
        },
      ),
    );
  }
}

/// Finds people: those you already share a chat with, then the whole server.
class PeoplePicker extends StatefulWidget {
  const PeoplePicker({
    super.key,
    required this.itemBuilder,
    this.exclude = const {},
    this.header,
  });

  final Widget Function(BuildContext context, User user) itemBuilder;
  final Set<String> exclude;

  /// Shown above the list while nothing is being searched.
  final Widget? header;

  @override
  State<PeoplePicker> createState() => _PeoplePickerState();
}

class _PeoplePickerState extends State<PeoplePicker> {
  var _query = '';
  List<User>? _found;
  String? _problem;

  Future<void> _search(String query) async {
    setState(() {
      _query = query;
      _problem = null;
      _found = null;
    });
    if (query.length < 2) return;
    List<User>? found;
    String? problem;
    try {
      found = await context.read<ChatStore>().api.searchUsers(query);
    } on Exception catch (error) {
      problem = describeError(error);
    }
    // An answer to an older question must not replace a newer one.
    if (!mounted || query != _query) return;
    setState(() {
      _found = found;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = _query.length >= 2;
    final people = [
      for (final user
          in isSearching
              ? _found ?? const <User>[]
              : context.read<ChatStore>().contacts)
        if (!widget.exclude.contains(user.id)) user,
    ];
    return PageBody(
      children: [
        SearchField(hint: 'Name, username or headline', onSearch: _search),
        if (!isSearching) ?widget.header,
        if (people.isNotEmpty)
          Panel(
            children: [
              for (final user in people) widget.itemBuilder(context, user),
            ],
          )
        else if (isSearching)
          _noResults()
        else
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Search for someone to get started',
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _noResults() {
    if (_problem case final problem?) {
      return EmptyState(
        icon: CupertinoIcons.wifi_slash,
        title: 'Search did not work',
        body: problem,
      );
    }
    if (_found == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return const EmptyState(
      icon: CupertinoIcons.person_crop_circle_badge_xmark,
      title: 'Nobody found',
      body: 'Check the spelling, or ask them for their username.',
    );
  }
}

class PersonTile extends StatelessWidget {
  const PersonTile(this.user, {super.key, this.onTap, this.trailing});

  final User user;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    leading: PersonAvatar(user, size: 46),
    title: Text(user.displayName),
    subtitle: Text(
      user.headline.isEmpty ? '@${user.username}' : user.headline,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: trailing,
  );
}
