import "package:presentor_test/src/lint_level.dart";

/// What can be wrong with how a picture moves.
enum MotionRule {
  /// The light goes up and down again and again.
  flicker,

  /// One frame is unlike the frames around it, or the whole picture hops.
  jump,

  /// The picture stands still where it should move.
  frozen,

  /// The picture moves in jerks, or stops dead.
  uneven,
}

/// One thing that is wrong with the motion of a series of frames.
class MotionFinding {
  /// What [rule] found from the frame [first] to the frame [last].
  const MotionFinding({
    required this.rule,
    required this.level,
    required this.message,
    required this.first,
    required this.last,
  });

  /// The rule that found it.
  final MotionRule rule;

  /// How serious it is.
  final LintLevel level;

  /// What is wrong, in words.
  final String message;

  /// The first frame that shows it, counting from 0.
  final int first;

  /// The last frame that shows it.
  final int last;

  @override
  String toString() =>
      "${level.name} ${rule.name} in frames $first to $last: $message";
}
