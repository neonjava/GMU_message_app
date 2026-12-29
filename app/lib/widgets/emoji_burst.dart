import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

/// Throws a handful of [emoji] into the air above everything else.
void burstEmoji(BuildContext context, String emoji, Offset from) {
  if (MediaQuery.disableAnimationsOf(context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _Burst(emoji: emoji, from: from, onDone: () => entry.remove()),
    ),
  );
  Overlay.of(context).insert(entry);
}

class _Burst extends StatefulWidget {
  const _Burst({required this.emoji, required this.from, required this.onDone});

  final String emoji;
  final Offset from;
  final VoidCallback onDone;

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _glyph = TextPainter(
    text: TextSpan(text: widget.emoji, style: const TextStyle(fontSize: 30)),
    textDirection: TextDirection.ltr,
  )..layout();
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final random = Random();
    _pieces = [
      for (var i = 0; i < 12; i++)
        (
          // A fan that opens upwards.
          direction: -pi / 2 + (i / 11 - 0.5) * 2.2 + random.nextDouble() * 0.2,
          speed: 210 + random.nextDouble() * 190,
          size: 0.55 + random.nextDouble() * 0.75,
          spin: (random.nextDouble() - 0.5) * 4,
        ),
    ];
    unawaited(
      _time.forward().whenComplete(() {
        if (mounted) widget.onDone();
      }),
    );
  }

  @override
  void dispose() {
    _time.dispose();
    _glyph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _BurstPainter(_glyph, _pieces, widget.from, _time),
  );
}

typedef _Piece = ({double direction, double speed, double size, double spin});

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.glyph, this.pieces, this.from, this.time)
    : super(repaint: time);

  final TextPainter glyph;
  final List<_Piece> pieces;
  final Offset from;
  final Animation<double> time;

  static const _gravity = 620.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value * 1.1;
    // Pieces shrink away at the end. Fading emoji would need a layer each.
    final life = 1 - Curves.easeInCubic.transform(time.value);
    final appear = Curves.easeOutBack.transform(min(1, time.value * 6));
    for (final piece in pieces) {
      final at =
          from +
          Offset.fromDirection(piece.direction, piece.speed * t) +
          Offset(0, _gravity * t * t / 2);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(piece.spin * t)
        ..scale(piece.size * life * appear);
      glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}
