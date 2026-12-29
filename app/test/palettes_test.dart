import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/theme/palettes.dart';

double contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  final (light, dark) = la > lb ? (la, lb) : (lb, la);
  return (light + 0.05) / (dark + 0.05);
}

/// Soft colours are the point of these themes. This keeps "soft" from turning
/// into "hard to read": 4.5 is the WCAG AA minimum for normal text.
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
      final light = p.base.computeLuminance();
      expect(p.isDark ? light < 0.05 : light > 0.6, isTrue);
      expect(light, greaterThan(0.005), reason: 'soft, not black');
    });
  }

  test('avatar initials are readable', () {
    // Initials are large and bold, for which WCAG asks 3 instead of 4.5.
    for (final (light, _) in avatarColours) {
      expect(contrast(Colors.white, light), greaterThanOrEqualTo(3));
    }
  });
}
