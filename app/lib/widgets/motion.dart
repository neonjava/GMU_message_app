import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Scrolls with a soft bounce at the ends, on every platform.
class SoftScrollBehavior extends MaterialScrollBehavior {
  const SoftScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Remembers when a page opened, so that [Entrance] only plays then and not
/// each time a row scrolls back into view.
class OpenedAt extends InheritedWidget {
  const OpenedAt(this.time, {super.key, required super.child});

  final DateTime time;

  static bool isRecent(BuildContext context) {
    final opened = context.getInheritedWidgetOfExactType<OpenedAt>();
    return opened == null ||
        DateTime.now().difference(opened.time) < const Duration(seconds: 1);
  }

  @override
  bool updateShouldNotify(OpenedAt old) => false;
}

/// Lets something rise into place shortly after what comes before it.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.order = 0,
    this.step = const Duration(milliseconds: 45),
  });

  final Widget child;

  /// Its place in the sequence, from 0.
  final int order;

  /// Time between one and the next.
  final Duration step;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  static const _rise = Duration(milliseconds: 520);

  late final _delay = widget.step * widget.order.clamp(0, 12);
  late final _controller = AnimationController(
    vsync: this,
    duration: _delay + _rise,
  );
  late final _progress = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delay.inMicroseconds / (_delay + _rise).inMicroseconds,
      1,
      curve: Curves.easeOutQuint,
    ),
  );
  var _hasDecided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isStill = MediaQuery.disableAnimationsOf(context);
    if (_hasDecided && !isStill) return;
    _hasDecided = true;
    if (isStill || !OpenedAt.isRecent(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    child: AnimatedBuilder(
      animation: _progress,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 26 * (1 - _progress.value)),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

/// Lets a row of a list glide when its [index] changes. All rows have to be
/// equally high, and the list has to find them by key.
class GlideToIndex extends StatefulWidget {
  const GlideToIndex({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<GlideToIndex> createState() => _GlideToIndexState();
}

class _GlideToIndexState extends State<GlideToIndex>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    value: 1,
  );

  /// In row heights, like [_offset].
  var _from = 0.0;

  double get _offset =>
      _from *
      (1 - Curves.easeInOutCubicEmphasized.transform(_controller.value));

  @override
  void didUpdateWidget(GlideToIndex old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    // Starts from where it is right now, even in the middle of a glide.
    _from = _offset + old.index - widget.index;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) =>
        FractionalTranslation(translation: Offset(0, _offset), child: child),
    child: widget.child,
  );
}

/// Gives a little under the finger and springs back.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.to = 0.96});

  final Widget child;
  final double to;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  var _isDown = false;

  void _set(bool isDown) {
    if (isDown != _isDown) setState(() => _isDown = isDown);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _isDown ? widget.to : 1,
      duration: Duration(milliseconds: _isDown ? 110 : 320),
      curve: _isDown ? Curves.easeOut : springy,
      child: widget.child,
    ),
  );
}

/// Swaps its child with a small pop when the child's key changes.
class PopSwitcher extends StatelessWidget {
  const PopSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    switchInCurve: springy,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) =>
        ScaleTransition(scale: animation, child: child),
    child: child,
  );
}

/// Swaps one line of text for another: the old one leaves upwards.
class TextSwitcher extends StatelessWidget {
  const TextSwitcher(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 260),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.centerLeft,
      children: [...previous, ?current],
    ),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: Offset(0, child.key == ValueKey(text) ? 0.5 : -0.5),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: Text(
      text,
      key: ValueKey(text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}

/// Lets a picture of someone fly from one page to the next.
class AvatarHero extends StatelessWidget {
  const AvatarHero({super.key, required this.id, required this.child});

  /// Null for a copy that should stay where it is.
  final String? id;
  final Widget child;

  @override
  Widget build(BuildContext context) => id == null
      ? child
      : Hero(tag: 'avatar-$id', transitionOnUserGestures: true, child: child);
}
