import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../data/chat_store.dart';
import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// Initials on a gradient. People are round and groups are squarish, which
/// tells them apart in a list before reading a word.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.size,
    required this.colour,
    required this.child,
    this.isRound = true,
  });

  final double size;
  final (Color, Color) colour;
  final Widget child;
  final bool isRound;

  @override
  Widget build(BuildContext context) {
    final rim = BorderSide(
      color: context.palette.light(0.55),
      width: size > 60 ? 2 : 1.2,
    );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        shape: isRound
            ? CircleBorder(side: rim)
            : smooth(size * 0.34, side: rim),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colour.$1, colour.$2],
        ),
      ),
      child: child,
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials(this.name, this.size);

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    initials(name),
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      fontFamily: displayFont,
      fontWeight: FontWeight.w700,
      fontSize: size * 0.38,
      height: 1.1,
      color: Colors.white,
    ),
  );
}

String initials(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  final letters = words.length == 1
      ? words.first.characters.take(1)
      : [words.first, words.last].map((word) => word.characters.first);
  return letters.join().toUpperCase();
}

class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.user, {super.key, this.size = 52, this.isOnline});

  final User user;
  final double size;

  /// Null hides the dot.
  final bool? isOnline;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tile = _Tile(
      size: size,
      colour: user.isDeleted
          ? (p.inkSoft.withValues(alpha: 0.5), p.inkSoft.withValues(alpha: 0.7))
          : avatarColours[user.colour % avatarColours.length],
      child: user.isDeleted
          ? Icon(
              CupertinoIcons.person_fill,
              color: Colors.white,
              size: size * 0.5,
            )
          : _Initials(user.displayName, size),
    );
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          tile,
          if (isOnline ?? false)
            Positioned(
              right: size * 0.01,
              bottom: size * 0.01,
              child: Container(
                width: size * 0.27,
                height: size * 0.27,
                decoration: BoxDecoration(
                  color: const Color(0xFF2FA866),
                  shape: BoxShape.circle,
                  border: Border.all(color: p.solid, width: 2.2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class GroupAvatar extends StatelessWidget {
  const GroupAvatar({
    super.key,
    required this.id,
    required this.title,
    this.size = 52,
  });

  final String id;
  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Any stable number will do, as long as every device picks the same one.
    final number = id.codeUnits.fold(0, (sum, unit) => sum + unit);
    return ExcludeSemantics(
      child: _Tile(
        size: size,
        isRound: false,
        colour: avatarColours[number % avatarColours.length],
        child: _Initials(title, size * 0.9),
      ),
    );
  }
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar(this.chat, {super.key, required this.store, this.size = 52});

  final Conversation chat;
  final ChatStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!chat.isDirect) {
      return GroupAvatar(id: chat.id, title: chat.title, size: size);
    }
    final other = store.other(chat);
    return PersonAvatar(other, size: size, isOnline: store.isOnline(other.id));
  }
}
