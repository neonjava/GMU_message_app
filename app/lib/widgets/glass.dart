import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';
import 'smoothness.dart';

/// Loads the lens shader once, before the first frame.
///
/// Bending light needs the Impeller renderer, which Android phones have and
/// browsers do not. Without it glass still blurs, tints and shines.
abstract final class Lens {
  static ui.FragmentProgram? _program;

  static Future<void> load() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/lens.frag');
    } on Object catch (error) {
      debugPrint('Glass without refraction: $error');
    }
  }
}

/// A pane of liquid glass: it blurs and bends what is behind it, takes on some
/// of its colour, and catches light along its rim.
///
/// Every pane reads back what was drawn so far, which costs time on each
/// frame. Use it for the few things that float above moving content. On the
/// still wallpaper, [GlassPanel] looks the same and is nearly free.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 999,
    this.tint = 0.42,
    this.blur = 14,
  });

  final Widget child;

  /// Large values give a capsule.
  final double radius;

  /// How much white is in the glass. More makes text on it easier to read.
  final double tint;
  final double blur;

  @override
  Widget build(BuildContext context) {
    // Follows the operating system's "increase contrast" setting.
    final solid = MediaQuery.highContrastOf(context);
    return ValueListenableBuilder(
      valueListenable: Smoothness.instance,
      child: child,
      builder: (context, isLive, child) => _pane(
        context,
        isLive: isLive,
        // Without blur, what is behind the pane must not show through.
        tint: solid || !isLive ? max(tint, blur < 1 ? 0 : 0.96) : tint,
        child: child!,
      ),
    );
  }

  Widget _pane(
    BuildContext context, {
    required bool isLive,
    required double tint,
    required Widget child,
  }) {
    final p = context.palette;
    return CustomPaint(
      painter: _ShadowPainter(radius, p),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: _LensBackdrop(
          isLive: isLive,
          radius: radius,
          blur: blur,
          route: ModalRoute.of(context),
          swipe: Scrollable.maybeOf(context, axis: Axis.horizontal)?.position,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
          shine: p.shine,
          child: CustomPaint(
            painter: _FillPainter(p.glass, tint),
            foregroundPainter: _RimPainter(radius, p),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

class _LensBackdrop extends SingleChildRenderObjectWidget {
  const _LensBackdrop({
    required this.isLive,
    required this.radius,
    required this.blur,
    required this.route,
    required this.swipe,
    required this.pixelRatio,
    required this.shine,
    super.child,
  });

  /// Whether to show what is behind the glass at all.
  final bool isLive;
  final double radius;
  final double blur;
  final ModalRoute<Object?>? route;

  /// The position of the pages it is on, if they can be swiped.
  final Listenable? swipe;
  final double pixelRatio;

  /// How bright the rim lights up.
  final double shine;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLensBackdrop(radius, blur, route, swipe, pixelRatio, shine)
        ..isLive = isLive;

  @override
  void updateRenderObject(
    BuildContext context,
    // ignore: library_private_types_in_public_api
    _RenderLensBackdrop renderObject,
  ) => renderObject
    ..isLive = isLive
    ..update(radius, blur, route, swipe, pixelRatio, shine);
}

class _RenderLensBackdrop extends RenderProxyBox {
  _RenderLensBackdrop(
    this._radius,
    this._blur,
    this._route,
    this._swipe,
    this._pixelRatio,
    this._shine,
  );

  var _isLive = true;
  set isLive(bool value) {
    if (value == _isLive) return;
    _isLive = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  double _radius;
  double _blur;
  ModalRoute<Object?>? _route;
  Listenable? _swipe;
  double _pixelRatio;
  double _shine;
  final ui.FragmentShader? _shader = Lens._program?.fragmentShader();
  final _blurLayer = LayerHandle<BackdropFilterLayer>();

  void update(
    double radius,
    double blur,
    ModalRoute<Object?>? route,
    Listenable? swipe,
    double pixelRatio,
    double shine,
  ) {
    if (route != _route || swipe != _swipe) {
      if (attached) _unfollow();
      _route = route;
      _swipe = swipe;
      if (attached) _follow();
    }
    if (radius == _radius &&
        blur == _blur &&
        pixelRatio == _pixelRatio &&
        shine == _shine) {
      return;
    }
    _radius = radius;
    _blur = blur;
    _pixelRatio = pixelRatio;
    _shine = shine;
    markNeedsPaint();
  }

  // Pages slide without being painted again. Once one stops, the lens has to
  // be told where it ended up.
  void _follow() {
    _route?.animation?.addStatusListener(_onStatus);
    _route?.secondaryAnimation?.addStatusListener(_onStatus);
    _swipe?.addListener(markNeedsPaint);
  }

  void _unfollow() {
    _route?.animation?.removeStatusListener(_onStatus);
    _route?.secondaryAnimation?.removeStatusListener(_onStatus);
    _swipe?.removeListener(markNeedsPaint);
  }

  void _onStatus(AnimationStatus status) {
    if (!status.isAnimating) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _follow();
  }

  @override
  void detach() {
    _unfollow();
    super.detach();
  }

  @override
  void dispose() {
    _blurLayer.layer = null;
    _shader?.dispose();
    super.dispose();
  }

  @override
  bool get alwaysNeedsCompositing => _isLive;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_isLive) {
      _blurLayer.layer = null;
      layer = null;
      super.paint(context, offset);
      return;
    }
    final blur = ui.ImageFilter.compose(
      outer: const ColorFilter.matrix(_vivid),
      inner: ui.ImageFilter.blur(
        sigmaX: _blur,
        sigmaY: _blur,
        tileMode: TileMode.mirror,
      ),
    );
    final shader = _shader;
    if (shader == null) {
      _blurLayer.layer = null;
      layer = _filtered(layer as BackdropFilterLayer?, blur);
    } else {
      // Two steps instead of one composed filter: after a blur, the engine
      // hands over a cropped picture, and the shader could not tell where on
      // the screen it is.
      final first = _blurLayer.layer = _filtered(_blurLayer.layer, blur);
      context.pushLayer(first, (_, _) {}, offset);
      layer = _filtered(layer as BackdropFilterLayer?, _lens(shader));
    }
    context.pushLayer(layer!, super.paint, offset);
  }

  static BackdropFilterLayer _filtered(
    BackdropFilterLayer? old,
    ui.ImageFilter filter,
  ) => (old ?? BackdropFilterLayer())
    ..filter = filter
    ..blendMode = BlendMode.srcOver;

  ui.ImageFilter _lens(ui.FragmentShader shader) {
    // The shader works in physical pixels of the whole screen.
    final corner = localToGlobal(Offset.zero) * _pixelRatio;
    final pane = size * _pixelRatio;
    final rim = min(pane.shortestSide / 2, 22 * _pixelRatio);
    shader
      ..setFloat(2, corner.dx)
      ..setFloat(3, corner.dy)
      ..setFloat(4, pane.width)
      ..setFloat(5, pane.height)
      ..setFloat(6, _radius * _pixelRatio)
      ..setFloat(7, rim)
      ..setFloat(8, rim * 1.5)
      ..setFloat(9, _shine);
    return ui.ImageFilter.shader(shader);
  }

  /// Raises saturation by half, so colour survives the blur and the white.
  static const _vivid = <double>[
    1.394, -0.358, -0.036, 0, 0, //
    -0.106, 1.142, -0.036, 0, 0,
    -0.106, -0.358, 1.464, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// A soft shadow around the glass, but not under it, where it would show
/// through.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius, this.palette);

  final double radius;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final pane = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(min(radius, size.shortestSide / 2)),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(60))
          ..addRRect(pane),
      )
      ..drawRRect(
        pane.shift(const Offset(0, 7)),
        Paint()
          ..color = palette.isDark
              ? Colors.black.withValues(alpha: 0.34)
              : palette.ink.withValues(alpha: 0.15)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.radius != radius || old.palette != palette;
}

class _FillPainter extends CustomPainter {
  const _FillPainter(this.colour, this.tint);

  final Color colour;
  final double tint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colour.withValues(alpha: min(1, tint + 0.12)),
            colour.withValues(alpha: tint),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_FillPainter old) =>
      old.tint != tint || old.colour != colour;
}

/// The bright line where the edge of the glass catches the light.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius, this.palette);

  final double radius;
  final Palette palette;

  static const width = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(min(radius, size.shortestSide / 2)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.light(0.95),
            palette.light(0.25),
            palette.light(0.2),
            palette.light(0.7),
          ],
          stops: const [0, 0.4, 0.65, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.palette != palette;
}

/// Looks like [Glass] on the wallpaper, which is already smooth, so there is
/// nothing to blur. A page can have as many as it likes.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = Corners.panel,
    this.tint = 0.5,
  });

  final Widget child;
  final double radius;
  final double tint;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: CustomPaint(
      painter: _FillPainter(context.palette.glass, tint),
      // On black, being lighter is enough to stand out.
      foregroundPainter: context.palette.isDark
          ? null
          : _RimPainter(radius, context.palette),
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}

/// A round or capsule-shaped button of glass that gives a little when pressed.
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.icon,
    this.size = 46,
  });

  /// Read out by screen readers and shown on hover.
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final double size;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  var _isDown = false;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.label,
    child: AnimatedScale(
      scale: _isDown ? 1.12 : 1,
      duration: const Duration(milliseconds: 220),
      curve: springy,
      child: Glass(
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: widget.onPressed,
          onHighlightChanged: (isDown) => setState(() => _isDown = isDown),
          child: SizedBox.square(
            dimension: widget.size,
            child: Icon(
              widget.icon,
              size: 22,
              color: context.palette.ink,
              semanticLabel: widget.label,
            ),
          ),
        ),
      ),
    ),
  );
}
