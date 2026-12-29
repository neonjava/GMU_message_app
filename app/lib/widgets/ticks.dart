import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../theme/app_theme.dart';
import 'motion.dart';

enum Tick {
  waiting('Waiting to send'),
  failed('Not sent'),
  sent('Sent'),
  delivered('Delivered'),
  read('Read');

  const Tick(this.label);

  final String label;
}

/// How far one of my messages has got. In a group, the slowest member decides.
Tick tickFor(Message message, Conversation chat, String meId) {
  final others = chat.members.where((member) => member.userId != meId);
  if (others.isEmpty) return Tick.sent;
  if (others.every((member) => member.readSeq >= message.seq)) return Tick.read;
  if (others.every((member) => member.deliveredSeq >= message.seq)) {
    return Tick.delivered;
  }
  return Tick.sent;
}

class Ticks extends StatelessWidget {
  const Ticks(this.tick, {super.key, this.isOnColour = false});

  final Tick tick;

  /// True on my own messages, whose background is dark enough for white.
  final bool isOnColour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PopSwitcher(
      child: Icon(
        key: ValueKey(tick),
        switch (tick) {
          Tick.waiting => CupertinoIcons.clock,
          Tick.failed => CupertinoIcons.exclamationmark_circle_fill,
          Tick.sent => Icons.check_rounded,
          Tick.delivered => Icons.done_all_rounded,
          Tick.read => CupertinoIcons.checkmark_seal_fill,
        },
        size: tick == Tick.sent || tick == Tick.delivered ? 16 : 14,
        semanticLabel: tick.label,
        color: isOnColour
            ? Colors.white
            : switch (tick) {
                Tick.failed => Theme.of(context).colorScheme.error,
                Tick.read => p.accent,
                _ => p.inkSoft,
              },
      ),
    );
  }
}
