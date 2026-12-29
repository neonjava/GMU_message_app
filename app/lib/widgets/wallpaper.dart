import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// The graded backdrop of every page: soft lights that melt into each other.
///
/// It never moves. A moving backdrop would force every pane of glass to be
/// computed again on every frame, and it would distract from the messages.
class Wallpaper extends StatefulWidget {
  const Wallpaper({super.key, required this.child});

  final Widget child;

  @override
  State<Wallpaper> createState() => _WallpaperState();
}

class _WallpaperState extends State<Wallpaper> {
  final _picture = WallpaperPicture();

  @override
  void dispose() {
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(
          painter: WallpaperPainter(context.palette, _picture),
        ),
      ),
      widget.child,
    ],
  );
}

/// The finished wallpaper. Browsers draw the whole window again on every
/// frame, and four gradients of that size are most of the work.
class WallpaperPicture {
  /// It has no detail, so a small picture is enough.
  static const _scale = 0.5;

  ui.Image? _image;
  Palette? _palette;
  Size? _size;

  ui.Image get(Palette palette, Size size) {
    final old = _image;
    if (old != null && palette == _palette && size == _size) return old;
    old?.dispose();
    final recorder = ui.PictureRecorder();
    final small = Size(
      (size.width * _scale).ceilToDouble(),
      (size.height * _scale).ceilToDouble(),
    );
    _paintLights(Canvas(recorder), small, palette);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      small.width.toInt(),
      small.height.toInt(),
    );
    picture.dispose();
    _palette = palette;
    _size = size;
    return _image = image;
  }

  void dispose() => _image?.dispose();
}

class WallpaperPainter extends CustomPainter {
  const WallpaperPainter(this.palette, [this.picture]);

  final Palette palette;

  /// Keeps the result between frames. Small previews do without.
  final WallpaperPicture? picture;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final image = picture?.get(palette, size);
    if (image == null) return _paintLights(canvas, size, palette);
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(WallpaperPainter old) => old.palette != palette;
}

void _paintLights(Canvas canvas, Size size, Palette palette) {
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
