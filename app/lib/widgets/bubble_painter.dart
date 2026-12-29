import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Paints the bubble and, on my messages, the part of one large gradient that
/// spans the whole screen. Scrolling therefore changes a message's colour.
class BubblePainter extends CustomPainter {
  BubblePainter({
    required this.isMine,
    required this.hasTail,
    required this.top,
    required this.bottom,
    required this.glass,
    required this.screen,
    required this.context,
    required this.scroll,
  }) : super(repaint: isMine ? scroll : null);

  final bool isMine;
  final bool hasTail;
  final Color top;
  final Color bottom;
  final Color glass;
  final double screen;
  final BuildContext context;
  final Listenable? scroll;

  Path _shape(Size size) {
    const r = Radius.circular(Corners.bubble);
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, r));
    if (!hasTail) return body;
    // A small curl out of the lower corner, drawn for the right side.
    final (w, h) = (size.width, size.height);
    final tail = Path()
      ..moveTo(w - 1, h - 18)
      ..cubicTo(w - 1, h - 8, w + 1, h - 3, w + 6, h)
      ..cubicTo(w - 1, h + 1, w - 7, h - 1, w - 12, h - 5)
      ..close();
    final whole = Path.combine(PathOperation.union, body, tail);
    if (isMine) return whole;
    return whole.transform(
      (Matrix4.translationValues(w, 0, 0)..scaleByDouble(-1, 1, 1, 1)).storage,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _shape(size);
    if (!isMine) {
      canvas.drawPath(path, Paint()..color = glass);
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    final y = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero).dy
        : 0.0;
    canvas
      ..drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, bottom],
          ).createShader(Rect.fromLTWH(0, -y, size.width, screen)),
      )
      // A breath of light along the upper edge.
      ..save()
      ..clipPath(path)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.center,
            colors: [
              Colors.white.withValues(alpha: 0.38),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(BubblePainter old) =>
      // A new message pushes the others up, which changes their colours.
      isMine ||
      old.hasTail != hasTail ||
      old.top != top ||
      old.bottom != bottom ||
      old.glass != glass ||
      old.screen != screen;
}
