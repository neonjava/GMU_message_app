import 'package:flutter/material.dart';

import 'motion.dart';

enum ButtonLook { filled, outlined, plain }

/// A button that shows progress and ignores taps while its action runs.
class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.look = ButtonLook.filled,
    this.isCompact = false,
    this.icon,
  });

  final String label;

  /// Null disables the button.
  final Future<void> Function()? onPressed;
  final ButtonLook look;
  final bool isCompact;

  /// Shown before the label.
  final Widget? icon;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  var _isBusy = false;

  Future<void> _run() async {
    setState(() => _isBusy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Widget _swap(Widget child) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 200),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final onPressed = _isBusy || widget.onPressed == null ? null : _run;
    final size = widget.isCompact ? const Size(64, 44) : null;
    final child = _isBusy
        ? SizedBox.square(
            key: const ValueKey('busy'),
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              semanticsLabel: widget.label,
            ),
          )
        : Row(
            key: const ValueKey('label'),
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              ?widget.icon,
              Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
            ],
          );
    final button = switch (widget.look) {
      ButtonLook.filled => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(minimumSize: size),
        child: _swap(child),
      ),
      ButtonLook.outlined => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(minimumSize: size),
        child: _swap(child),
      ),
      ButtonLook.plain => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
        child: _swap(child),
      ),
    };
    return onPressed == null ? button : PressScale(child: button);
  }
}
