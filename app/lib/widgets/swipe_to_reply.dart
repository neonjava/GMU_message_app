import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Drag a message to the right to answer it.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.child, required this.onReply});

  final Widget child;
  final VoidCallback? onReply;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  static const _trigger = 56.0;
  var _offset = 0.0;
  var _isDragging = false;

  void _onUpdate(DragUpdateDetails details) {
    final before = _offset;
    setState(() {
      _isDragging = true;
      _offset = (_offset + details.delta.dx).clamp(0, _trigger + 16);
    });
    if (before < _trigger && _offset >= _trigger) {
      HapticFeedback.selectionClick();
    }
  }

  void _onEnd() {
    if (_offset >= _trigger) widget.onReply!();
    setState(() {
      _isDragging = false;
      _offset = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onReply == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: (_) => _onEnd(),
      onHorizontalDragCancel: _onEnd,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_offset > 0)
            Opacity(
              opacity: (_offset / _trigger).clamp(0, 1),
              child: Icon(Icons.reply_rounded, color: context.palette.accent),
            ),
          AnimatedContainer(
            duration: _isDragging
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_offset, 0, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
