import "package:presentor_test/src/motion/flicker_check.dart";
import "package:presentor_test/src/motion/jump_check.dart";
import "package:presentor_test/src/motion/light_grid.dart";
import "package:presentor_test/src/motion/light_series.dart";
import "package:presentor_test/src/motion/motion_finding.dart";
import "package:presentor_test/src/motion/pace_check.dart";
import "package:presentor_test/src/motion/recent_light.dart";

/// Watches a series of frames that follow each other and says what is wrong
/// with how they move: light that flickers, jumps, a picture that stands still
/// where it should move, and uneven motion.
///
/// Give it every frame, as one that is left out is a jump, and at the 60
/// frames a second a talk plays at, as some flicker shows only then:
///
/// ```dart
/// final watch = MotionWatch(fps: 60);
/// for (final picture in pictures) {
///   watch.add(LightGrid.ofRgba(picture, width: 320, height: 180));
/// }
/// watch.finish().forEach(print);
/// ```
///
/// It is meant to be right when it speaks up, and stays silent about what it
/// cannot tell from motion that is meant: sparkle in a part that moves, which
/// looks like the glitter of water, a part that flickers slower than every frame while other
/// things move, and a move that slows down and speeds up again.
class MotionWatch {
  /// Watches frames that come [fps] a second. With [keepsMoving] the picture
  /// has no reason to rest, so it is told when it does.
  MotionWatch({required this.fps, this.keepsMoving = false}) {
    if (fps > 0) return;
    throw ArgumentError.value(fps, "fps", "A film needs frames");
  }

  /// How many frames there are in a second.
  final int fps;

  /// Whether the picture should never rest.
  final bool keepsMoving;

  final _series = LightSeries();
  late final _recent = RecentLight(_series);
  late final _alternating = AlternatingLightCheck(_recent, fps: fps);
  late final _noisy = NoisyLightCheck(_recent, fps: fps);
  late final _swinging = SwingingLightCheck(_series, fps: fps);
  late final _jumps = JumpCheck(_series, fps: fps);

  /// How many frames were added.
  int get frames => _series.length;

  /// Adds the next frame.
  void add(LightGrid grid) {
    _series.add(grid);
    _recent.look();
    _alternating.look();
    _noisy.look();
    _swinging.look();
    _jumps.look();
  }

  /// What is wrong with the frames added so far, in their order.
  List<MotionFinding> finish() => [
    ..._alternating.finish(),
    ..._noisy.finish(),
    ..._swinging.finish(),
    ..._jumps.finish(),
    ...judgePace(_series, fps: fps, keepsMoving: keepsMoving),
  ]..sort((a, b) => a.first.compareTo(b.first));
}
