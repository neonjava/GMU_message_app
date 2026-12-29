import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// The graded backdrop of every page: soft lights that melt into each other.
///
/// It never moves. A moving backdrop would force every pane of glass to be
/// computed again on every frame, and it would distract from the messages.
class Wallpaper extends StatelessWidget {
  const Wallpaper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(painter: WallpaperPainter(context.palette)),
      ),
      child,
    ],
  );
}

class WallpaperPainter extends CustomPainter {
  const WallpaperPainter(this.palette);

  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = palette.base);
    const centres = [
      Alignment(-0.9, -0.95),
      Alignment(1.1, -0.45),
      Alignment(0.75, 1),
      Alignment(-1.1, 0.45),
    ];
    for (final (i, colour) in palette.glow.indexed) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: centres[i],
            // Relative to the shorter side: phones are tall, windows wide.
            radius: 0.62 * size.longestSide / size.shortestSide,
            colors: [colour, colour.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(WallpaperPainter old) => old.palette != palette;
}
