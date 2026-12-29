import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/session.dart';
import '../theme/app_theme.dart';
import '../theme/palettes.dart';
import 'theme_reveal.dart';
import 'wallpaper.dart';

/// Light and dark side by side, each as a small picture of a conversation.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  void _choose(BuildContext context, Palette palette, Offset from) {
    if (palette == context.palette) return;
    HapticFeedback.lightImpact();
    final session = context.read<Session>();
    ThemeReveal.of(context).play(() => session.palette = palette, from: from);
  }

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      for (final palette in Palette.all)
        Expanded(
          child: _Tile(
            palette,
            isSelected: palette == context.palette,
            onTap: (from) => _choose(context, palette, from),
          ),
        ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.palette, {required this.isSelected, required this.onTap});

  final Palette palette;
  final bool isSelected;

  /// Called with where on the screen the finger was.
  final ValueChanged<Offset> onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final middle = Color.lerp(p.mine.$1, p.mine.$2, 0.5)!;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${p.name} theme',
      excludeSemantics: true,
      onTap: () {
        final box = context.findRenderObject()! as RenderBox;
        onTap(box.localToGlobal(box.size.center(Offset.zero)));
      },
      child: GestureDetector(
        onTapUp: (details) => onTap(details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 132,
          padding: const EdgeInsets.all(4),
          decoration: ShapeDecoration(
            shape: smooth(
              24,
              side: BorderSide(
                color: isSelected
                    ? context.palette.accent
                    : context.palette.light(0.6),
                width: isSelected ? 2.5 : 1.2,
              ),
            ),
          ),
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(20),
            child: CustomPaint(
              painter: WallpaperPainter(p),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Icon(
                          p.isDark
                              ? CupertinoIcons.moon_fill
                              : CupertinoIcons.sun_max_fill,
                          size: 17,
                          color: p.ink,
                        ),
                        Expanded(
                          child: Text(
                            p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              color: p.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    _bar(Alignment.centerLeft, 0.62, [
                      p.glass.withValues(alpha: 0.75),
                      p.glass.withValues(alpha: 0.75),
                    ]),
                    const SizedBox(height: 6),
                    _bar(Alignment.centerRight, 0.7, [p.mine.$1, middle]),
                    const SizedBox(height: 6),
                    _bar(Alignment.centerRight, 0.45, [middle, p.mine.$2]),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(Alignment side, double width, List<Color> colours) =>
      FractionallySizedBox(
        alignment: side,
        widthFactor: width,
        child: Container(
          height: 16,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colours,
            ),
          ),
        ),
      );
}
