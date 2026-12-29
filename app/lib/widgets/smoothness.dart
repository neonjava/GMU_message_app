import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Notices when this device cannot keep up with live glass.
///
/// Some browsers draw without the graphics card. There, blurring what is
/// behind every pane makes scrolling stutter, so [Glass] turns to plain
/// frosted panes, which cost next to nothing.
class Smoothness extends ValueNotifier<bool> {
  Smoothness() : super(true);

  static final instance = Smoothness();

  /// A longer gap means nothing was moving, not that a frame was slow.
  static const _pause = Duration(milliseconds: 250);
  static const _slow = Duration(milliseconds: 28);
  static const _sample = 40;

  Duration? _last;
  var _frames = 0;
  var _slowFrames = 0;

  /// Phones start with plain panes: their browsers have little time to spare.
  /// Others keep live glass until frames turn out to be slow.
  void watchBrowser() {
    value = switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => false,
      _ => true,
    };
    SchedulerBinding.instance.addPersistentFrameCallback(add);
  }

  @visibleForTesting
  void add(Duration time) {
    final last = _last;
    _last = time;
    if (!value || last == null || time - last > _pause) return;
    _frames++;
    if (time - last > _slow) _slowFrames++;
    if (_frames < _sample) return;
    final isSmooth = _slowFrames < _sample / 2;
    _frames = _slowFrames = 0;
    // The frame is being built right now, too late to change it.
    if (!isSmooth) {
      SchedulerBinding.instance.addPostFrameCallback((_) => value = false);
    }
  }
}
