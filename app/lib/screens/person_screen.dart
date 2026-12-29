import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import '../data/chat_store.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/busy_button.dart';
import '../widgets/dialogs.dart';
import '../widgets/pages.dart';
import '../widgets/profile_header.dart';
import '../widgets/time_text.dart';

class PersonScreen extends StatelessWidget {
  const PersonScreen(this.initial, {super.key, this.heroId});

  final User initial;

  /// The chat this was opened from, whose picture flies over.
  final String? heroId;

  Future<void> _block(BuildContext context, ChatStore store, User user) async {
    final isSure = await confirm(
      context,
      title: 'Block ${user.displayName}?',
      body:
          'Neither of you can message the other, and they no longer see when '
          'you are online. They are not told.',
      action: 'Block',
    );
    if (isSure && context.mounted) {
      await attempt(context, () => store.setBlocked(user.id, blocked: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ChatStore>();
    final known = store.user(initial.id);
    final user = known.username.isEmpty && !known.isDeleted ? initial : known;
    final isBlocked = store.isBlocked(user.id);
    return GlassPage(
      body: PageBody(
        children: [
          const SizedBox(height: 8),
          ProfileHeader(
            user,
            heroId: isWide(context) ? null : heroId,
            isOnline: !isBlocked && store.isOnline(user.id),
          ),
          const SizedBox(height: 10),
          if (!user.isDeleted) ...[
            Text(
              isBlocked
                  ? 'Blocked'
                  : store.isOnline(user.id)
                  ? 'Online'
                  : lastSeen(context, user.lastSeenAt),
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 22),
            if (!isBlocked)
              BusyButton(
                label: 'Message',
                onPressed: () => messagePerson(context, user),
              ),
            const SizedBox(height: 10),
            BusyButton(
              label: isBlocked ? 'Unblock' : 'Block',
              look: ButtonLook.outlined,
              onPressed: () => isBlocked
                  ? attempt(
                      context,
                      () => store.setBlocked(user.id, blocked: false),
                    )
                  : _block(context, store, user),
            ),
          ],
        ],
      ),
    );
  }
}
