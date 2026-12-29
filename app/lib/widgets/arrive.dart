import 'package:flutter/material.dart';

/// Lets a new message push the others up and spring into place. Everything
/// that was already there just appears.
class Arrive extends StatefulWidget {
  const Arrive({
    super.key,
    required this.isNew,
    required this.fromRight,
    required this.child,
  });

  /// Only matters when the row is first shown.
  final bool isNew;
  final bool fromRight;
  final Widget child;

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.isNew ? 0 : 1,
  );
  late final _room = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.6, curve: Curves.easeOutCubic),
  );
  late final _pop = Tween(begin: 0.55, end: 1.0).animate(
    CurvedAnimation(parent: _controller, curve: const Cubic(0.3, 1.5, 0.55, 1)),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isCompleted) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _room.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) => Align(
      heightFactor: _room.value,
      alignment: Alignment.topCenter,
      child: Transform.scale(
        scale: _pop.value,
        alignment: widget.fromRight
            ? Alignment.bottomRight
            : Alignment.bottomLeft,
        child: child,
      ),
    ),
  );
}
