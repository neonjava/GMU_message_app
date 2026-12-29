import 'package:flutter/material.dart';

/// Every colour the app draws with. There are two: [day] and [night].
///
/// Both are soft on purpose, without pure white pages or black text and
/// without pure black at night. `palettes_test.dart` checks that text stays
/// readable on each of these colours.
class Palette {
  const Palette._({
    required this.name,
    required this.brightness,
    required this.base,
    required this.glow,
    required this.glass,
    required this.shine,
    required this.accent,
    required this.onAccent,
    required this.mine,
    required this.ink,
    required this.inkSoft,
    required this.danger,
  });

  final String name;
  final Brightness brightness;

  /// The wallpaper's main colour.
  final Color base;

  /// Four lights in the corners of the wallpaper, clockwise from top left.
  final List<Color> glow;

  /// What glass is tinted with.
  final Color glass;

  /// How strongly edges of glass catch the light, from 0 to 1.
  final double shine;

  /// Buttons, links and selection.
  final Color accent;
  final Color onAccent;

  /// My messages run from the first colour at the top of the screen to the
  /// second at the bottom. Text on them is always white.
  final (Color, Color) mine;
  final Color ink;
  final Color inkSoft;
  final Color danger;

  bool get isDark => brightness == Brightness.dark;

  /// White that is dimmed at night: rims, borders and highlights.
  Color light(double alpha) => Colors.white.withValues(alpha: alpha * shine);

  /// Fill of fields and quiet buttons on glass.
  Color get well => Colors.white.withValues(alpha: isDark ? 0.09 : 0.5);

  /// Fill of what is picked: the current tab, the open chat.
  Color get raised => Colors.white.withValues(alpha: isDark ? 0.15 : 0.62);

  /// Opaque stand-in for glass, for the few places that need one.
  Color get solid => Color.lerp(base, glass, isDark ? 0.55 : 0.68)!;

  /// Somebody's own colour, as text.
  Color nameOf(int colour) {
    final (light, deep) = avatarColours[colour % avatarColours.length];
    return isDark ? Color.lerp(light, Colors.white, 0.5)! : deep;
  }

  static const day = Palette._(
    name: 'Light',
    brightness: Brightness.light,
    base: Color(0xFFD3DFF6),
    glow: [
      Color(0xFFB4D3FB),
      Color(0xFFD9C6F8),
      Color(0xFFF2CDE5),
      Color(0xFFB9E8EC),
    ],
    glass: Colors.white,
    shine: 1,
    accent: Color(0xFF2A4BB5),
    onAccent: Colors.white,
    mine: (Color(0xFF7445D4), Color(0xFF2B62DC)),
    ink: Color(0xFF1D2440),
    inkSoft: Color(0xFF444D6C),
    danger: Color(0xFFB3261E),
  );

  static const night = Palette._(
    name: 'Dark',
    brightness: Brightness.dark,
    base: Color(0xFF171C33),
    glow: [
      Color(0xFF25407A),
      Color(0xFF43306F),
      Color(0xFF55305C),
      Color(0xFF1B4A5C),
    ],
    glass: Color(0xFF465080),
    shine: 0.42,
    accent: Color(0xFFABBEFF),
    onAccent: Color(0xFF16214A),
    mine: (Color(0xFF7445D4), Color(0xFF2B62DC)),
    ink: Color(0xFFE7EAF7),
    inkSoft: Color(0xFFBCC3DC),
    danger: Color(0xFFFFABA3),
  );

  static const all = [day, night];

  /// Null when nothing was chosen yet.
  static Palette? byName(String? name) {
    for (final palette in all) {
      if (palette.name == name) return palette;
    }
    return null;
  }

  static Palette of(Brightness brightness) =>
      brightness == Brightness.dark ? night : day;
}

/// Avatar gradients, light to deep. White initials sit on top.
const avatarColours = [
  (Color(0xFFD9713F), Color(0xFFB4432F)),
  (Color(0xFFB57E1C), Color(0xFF8F5A12)),
  (Color(0xFF5E9440), Color(0xFF3F6F35)),
  (Color(0xFF2E9384), Color(0xFF1B6A6B)),
  (Color(0xFF3B8BC4), Color(0xFF27629F)),
  (Color(0xFF6B7BDB), Color(0xFF4650B0)),
  (Color(0xFF9A67CF), Color(0xFF7040A6)),
  (Color(0xFFD0608F), Color(0xFFA23A70)),
];
