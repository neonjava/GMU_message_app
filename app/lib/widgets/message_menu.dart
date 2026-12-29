import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import '../theme/app_theme.dart';
import 'dialogs.dart';
import 'glass.dart';

/// The long-press menu: everything else blurs away, the message stays, and the
/// reactions and actions grow out of it.
class MessageMenu extends PopupRoute<void> {
  MessageMenu({
    required this.place,
    required this.isMine,
    required this.bubble,
    required this.selected,
    required this.onReact,
    required this.items,
    required this.footnote,
  });

  /// Where the message was on screen when it was pressed.
  final Rect place;
  final bool isMine;
  final Widget bubble;

  /// My current reaction, if any.
  final String? selected;
  final ValueChanged<String> onReact;
  final List<MenuItem> items;
  final String? footnote;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Close menu';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  static const _reactionsHeight = 60.0;
  static const _gap = 10.0;
  static const _menuWidth = 250.0;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Material(
    // Taps beside the menu fall through to the barrier, which closes it.
    type: MaterialType.transparency,
    child: AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _build(context, animation),
    ),
  );

  Widget _build(BuildContext context, Animation<double> animation) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final safe = media.padding + const EdgeInsets.all(12);
    final fade = Curves.easeOut.transform(animation.value);
    final grow = animation.status == AnimationStatus.reverse
        ? fade
        : springy.transform(animation.value);
    final line = media.textScaler.scale(16) * 1.36;
    final menuHeight =
        items.length * (line + 29) + 12 + (footnote == null ? 0 : line + 19);

    // Keep the message where it was if there is room around it. Otherwise
    // slide it just far enough, and shrink it if it is taller than the screen.
    final room =
        screen.height -
        safe.vertical -
        _reactionsHeight -
        menuHeight -
        _gap * 2;
    final scale = min(1.0, max(0.3, room / place.height));
    final height = place.height * scale;
    final width = place.width * scale;
    final highest = safe.top + _reactionsHeight + _gap;
    final lowest = screen.height - safe.bottom - menuHeight - _gap - height;
    final target = place.top.clamp(highest, max(highest, lowest)).toDouble();
    final top = lerpDouble(place.top, target, fade)!;
    final left = isMine ? place.right - width : place.left;

    double besideMessage(double itemWidth) =>
        (isMine ? place.right - itemWidth : place.left)
            .clamp(safe.left, screen.width - safe.right - itemWidth)
            .toDouble();
    final corner = isMine ? Alignment.topRight : Alignment.topLeft;
    const reactionsWidth = 6 * 50.0 + 12;

    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16 * fade, sigmaY: 16 * fade),
              child: ColoredBox(
                color: context.palette.base.withValues(alpha: 0.35 * fade),
              ),
            ),
          ),
        ),
        Positioned(
          top: top,
          left: left,
          width: width,
          height: height,
          child: IgnorePointer(
            child: FittedBox(
              child: SizedBox.fromSize(size: place.size, child: bubble),
            ),
          ),
        ),
        Positioned(
          top: top - _reactionsHeight - _gap,
          left: besideMessage(reactionsWidth),
          child: Opacity(
            opacity: fade,
            child: Transform.scale(
              scale: 0.5 + 0.5 * grow,
              alignment: isMine ? Alignment.bottomRight : Alignment.bottomLeft,
              child: _reactions(context),
            ),
          ),
        ),
        Positioned(
          top: top + height + _gap,
          left: besideMessage(_menuWidth),
          width: _menuWidth,
          child: Opacity(
            opacity: fade,
            child: Transform.scale(
              scale: 0.7 + 0.3 * grow,
              alignment: corner,
              child: GlassPanel(
                tint: 0.72,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MenuItems(items),
                      if (footnote case final note?) ...[
                        const Divider(indent: 18, endIndent: 18),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                          child: Text(
                            note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _reactions(BuildContext context) => GlassPanel(
    radius: 999,
    tint: 0.72,
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final emoji in allowedReactions)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                Navigator.pop(context);
                onReact(emoji);
              },
              child: Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: emoji == selected
                      ? context.palette.accent.withValues(alpha: 0.25)
                      : null,
                ),
                child: Text(
                  emoji,
                  semanticsLabel: emoji == selected
                      ? 'Remove $emoji'
                      : 'React with $emoji',
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 27),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
