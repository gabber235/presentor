import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// One named move of the film: a beat of its stage in the script and a value
/// from 0 to 1 in the picture. The picture knows moves, never seconds, so a
/// move retimed in Studio takes its picture along.
class Move {
  /// Starts [at] seconds into its stage and takes [length] seconds.
  Move(this.name, this.at, this.length, [this.curve = Curves.easeInOutSine]);

  final String name;
  final double at;
  final double length;
  final Curve curve;
  late final done = Signal.constant(0.0, debugLabel: name);

  Script play(AnimationRef ref) => ref.beat(
    name,
    (length * 1000).round().ms,
    (time) => done(1, time, curve: curve),
    wait: (at * 1000).round().ms,
  );
}

/// The stretch of film between two clicks.
class Stretch {
  const Stretch(
    this.name,
    this.seconds,
    this.note,
    this.moves, {
    this.opens,
    this.clocks = const [],
  });

  final String name;
  final double seconds;
  final String note;
  final List<Move> moves;

  /// What happens at once when the stretch starts.
  final void Function(AnimationRef ref)? opens;

  /// The clocks that change their speed along the way.
  final List<Script Function(AnimationRef ref)> clocks;

  Script stage(AnimationRef ref) => ref.stage(name, (ref) sync* {
    opens?.call(ref);
    if (note.isNotEmpty) ref.say(note);
    ref.plan((seconds * 1000).round().ms);
    if (moves.isEmpty) return;
    yield [
      for (final move in moves) move.play(ref),
      for (final clock in clocks) clock(ref),
    ].all();
  });
}

/// How far the film is: the value of every move and the seconds that pass
/// while it waits.
class Moment {
  const Moment(this.clock, this.passed, this.played);

  final double clock;

  /// Seconds the sea has been passing below the one plane.
  final double passed;
  final Map<Move, double> played;

  double call(Move move) => played[move] ?? 0;
}
