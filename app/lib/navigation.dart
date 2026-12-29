import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';
import 'package:provider/provider.dart';

import 'data/chat_store.dart';
import 'screens/chat_screen.dart';
import 'widgets/dialogs.dart';

/// From this width on, the chat list and the conversation sit side by side.
const wideLayout = 840.0;

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideLayout;

/// Which conversation is open, and optionally which message to show in it.
class OpenChat extends ValueNotifier<({String id, String? messageId})?> {
  OpenChat() : super(null);
}

/// Opens a conversation from anywhere: beside the list on a wide screen, as a
/// page of its own on a phone.
void openChat(BuildContext context, String id, {String? messageId}) {
  final open = context.read<OpenChat>();
  final navigator = Navigator.of(context);
  final wide = isWide(context);
  navigator.popUntil((route) => route.isFirst);
  open.value = (id: id, messageId: messageId);
  if (wide) return;
  navigator
      .push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(id, messageId: messageId),
        ),
      )
      .then((_) {
        if (open.value?.id == id) open.value = null;
      });
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Opens the one-to-one chat with someone, creating it if there is none.
Future<void> messagePerson(BuildContext context, User user) async {
  late Conversation chat;
  final worked = await attempt(
    context,
    () async => chat = await context.read<ChatStore>().openDirect(user),
  );
  if (worked && context.mounted) openChat(context, chat.id);
}
