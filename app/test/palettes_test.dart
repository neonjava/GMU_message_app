import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/theme/palettes.dart';

double contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  final (light, dark) = la > lb ? (la, lb) : (lb, la);
  return (light + 0.05) / (dark + 0.05);
}

/// Keeps soft colours from becoming hard to read. 4.5 is the WCAG AA minimum
/// for normal text.
void main() {
  for (final p in Palette.all) {
    test('${p.name} stays readable', () {
      // The wallpaper blends these, so each is a worst case. Glass adds its
      // own colour on top, at least 40 percent of it.
      final wallpaper = [p.base, ...p.glow];
      final panels = [
        for (final colour in wallpaper) Color.lerp(colour, p.glass, 0.45)!,
      ];
      for (final back in [...wallpaper, ...panels, p.solid]) {
        expect(contrast(p.ink, back), greaterThanOrEqualTo(7), reason: 'text');
        for (final front in [p.inkSoft, p.accent]) {
          expect(contrast(front, back), greaterThanOrEqualTo(4.5));
        }
      }
      // White text on my own messages, anywhere between top and bottom.
      for (var t = 0.0; t <= 1; t += 0.1) {
        final back = Color.lerp(p.mine.$1, p.mine.$2, t)!;
        expect(contrast(Colors.white, back), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
      for (var colour = 0; colour < avatarColours.length; colour++) {
        for (final panel in panels) {
          expect(contrast(p.nameOf(colour), panel), greaterThanOrEqualTo(3));
        }
      }
      expect(contrast(Colors.white, p.unread), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onAction, p.action), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onDrop, p.isDark ? p.drop : p.solid), greaterThan(4.5));
      final light = p.base.computeLuminance();
      expect(p.isDark ? light < 0.05 : light > 0.6, isTrue);
    });
  }

  test('night is black, without a tint', () {
    for (final colour in [Palette.night.base, ...Palette.night.glow]) {
      expect(colour.computeLuminance(), lessThan(0.012));
      expect(colour.b - colour.r, lessThan(0.02), reason: 'no blue haze');
    }
  });

  test('avatar initials are readable', () {
    // Initials are large and bold, for which WCAG asks 3 instead of 4.5.
    for (final (light, _) in avatarColours) {
      expect(contrast(Colors.white, light), greaterThanOrEqualTo(3));
    }
  });
}
