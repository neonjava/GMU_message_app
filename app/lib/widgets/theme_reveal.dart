import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Switches themes like a drop of water: the new one spreads in a circle from
/// where it was touched, over a picture of the old one.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});

  final Widget child;

  static ThemeRevealState of(BuildContext context) =>
      context.findAncestorStateOfType<ThemeRevealState>()!;

  @override
  State<ThemeReveal> createState() => ThemeRevealState();
}

class ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _page = GlobalKey();
  late final _spread = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  ui.Image? _before;
  var _from = Offset.zero;

  /// Runs [change], which is expected to pick another theme.
  Future<void> play(VoidCallback change, {required Offset from}) async {
    if (_before != null) return;
    if (MediaQuery.disableAnimationsOf(context)) return change();
    final page =
        _page.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    try {
      final before = await page.toImage(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
      if (!mounted) return before.dispose();
      setState(() {
        _before = before;
        _from = from;
      });
    } on Object catch (error) {
      debugPrint('Theme changes without animation: $error');
      return change();
    }
    change();
    await _spread.forward(from: 0).orCancel.catchError((Object _) {});
    if (!mounted) return;
    setState(() {
      _before?.dispose();
      _before = null;
    });
  }

  @override
  void dispose() {
    _spread.dispose();
    _before?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _page, child: widget.child),
      if (_before case final before?)
        AbsorbPointer(
          child: CustomPaint(painter: _HolePainter(before, _from, _spread)),
        ),
    ],
  );
}

class _HolePainter extends CustomPainter {
  _HolePainter(this.before, this.from, this.spread) : super(repaint: spread);

  final ui.Image before;
  final Offset from;
  final Animation<double> spread;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    final farthest = [
      screen.topLeft,
      screen.topRight,
      screen.bottomLeft,
      screen.bottomRight,
    ].map((corner) => (corner - from).distance).reduce(max);
    final radius =
        Curves.easeInOutCubic.transform(spread.value) * (farthest + 24);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(screen)
          ..addOval(Rect.fromCircle(center: from, radius: radius)),
      )
      ..drawImageRect(
        before,
        Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
        screen,
        Paint(),
      )
      ..restore()
      // The rim of the drop.
      ..drawCircle(
        from,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..color = Colors.white.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
  }

  @override
  bool shouldRepaint(_HolePainter old) =>
      old.before != before || old.from != from;
}
