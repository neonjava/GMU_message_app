import 'dart:math';

import 'package:flutter/material.dart';

/// Google's G, on the white disc their guidelines ask for on coloured buttons.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: Padding(
      padding: EdgeInsets.all(5),
      child: CustomPaint(size: Size.square(16), painter: _MarkPainter()),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final ring = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const degree = pi / 180;
    for (final (start, sweep, colour) in const [
      (0.0, 45.0, Color(0xFF4285F4)),
      (45.0, 105.0, Color(0xFF34A853)),
      (150.0, 60.0, Color(0xFFFBBC05)),
      (210.0, 105.0, Color(0xFFEA4335)),
    ]) {
      canvas.drawArc(
        ring,
        start * degree,
        sweep * degree,
        false,
        paint..color = colour,
      );
    }
    canvas.drawRect(
      Rect.fromLTRB(
        size.width / 2,
        (size.height - stroke) / 2,
        size.width,
        (size.height + stroke) / 2,
      ),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}
