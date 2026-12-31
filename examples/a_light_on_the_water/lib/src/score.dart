import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

import "pace.dart";

/// Something that happens in the story, from 0 to 1. It knows seconds of the
/// story and never a stage, so it runs on over a click as if none was there.
class Move {
  const Move(this.start, this.length, [this.curve = const Settling()]);

  final double start;
  final double length;
  final Curve curve;

  double at(double now) =>
      curve.transform(((now - start) / length).clamp(0.0, 1.0));
}

/// The stretch of film between two clicks.
class Stretch {
  Stretch(
    this.name,
    this.start,
    this.seconds,
    this.note, {
    this.marks = const {},
    this.opens,
  });

  final String name;

  /// The second of the story it starts at.
  final double start;
  final double seconds;
  final String note;

  /// The seconds of the story at which something happens that Studio can move.
  final Map<String, double> marks;

  /// What happens at once when the stretch starts.
  final void Function(AnimationRef ref)? opens;

  /// How far along this stretch the story is. It never slows down or speeds up
  /// by itself: how something moves is up to the picture.
  late final travelled = Signal.constant(0.0, debugLabel: name);

  /// Whether nothing at all moves before the next click.
  bool get isStill => note.isEmpty;

  /// The stage of this stretch, which starts with [cast] on it.
  Script stage(AnimationRef ref, Story story, List<Actor> cast) =>
      ref.stage(name, (ref) sync* {
        yield [for (final actor in cast) actor.fadeIn(duration: 0.ms)].all();
        story.opens(ref, this);
        opens?.call(ref);
        ref.plan((seconds * 1000).round().ms);
        if (isStill) return;
        ref.say(note);
        yield ref.beat(
          "the story",
          (seconds * 1000).round().ms,
          (time) => travelled(1, time, curve: Curves.linear),
          marks: {
            for (final MapEntry(:key, :value) in marks.entries)
              key: (value - start) / seconds,
          },
        );
        story.rests(ref);
      });
}

/// The seconds of the story, over all stretches. They run on for a moment when
/// a stretch ends and grow out of that speed when the next one starts.
class Story {
  Story(this.stretches);

  final List<Stretch> stretches;

  late final _open = Signal.constant(0, debugLabel: "stretch");
  final _waited = ClockSignal(debugLabel: "waited");
  late final _carried = Signal.constant(0.0, debugLabel: "carried");

  void opens(AnimationRef ref, Stretch stretch) {
    ref
      ..set(_carried, ref.read(_waited))
      ..set(_waited.speed, 0.0)
      ..set(_waited, 0.0)
      ..set(_open, stretches.indexOf(stretch));
  }

  void rests(AnimationRef ref) => ref.set(_waited.speed, 1.0);

  /// The second the story is at.
  double now(SignalReader read) {
    final stretch = stretches[read(_open)];
    if (stretch.isStill) return stretch.start + stretch.seconds;
    final passed = read(stretch.travelled) * stretch.seconds;
    return stretch.start +
        passed +
        Coast(read(_carried)).ahead(passed, stretch.seconds) +
        Coast(read(_waited)).passed;
  }
}

/// One moment of the film.
@immutable
class Moment {
  const Moment(this.now, this.clock, this.passed);

  /// The second the story is at. It stops while the film waits.
  final double now;

  /// Seconds since the first click, which never stop.
  final double clock;

  /// Seconds since the one plane set out alone, which never stop either.
  final double passed;

  double call(Move move) => move.at(now);

  @override
  bool operator ==(Object other) =>
      other is Moment &&
      other.now == now &&
      other.clock == clock &&
      other.passed == passed;

  @override
  int get hashCode => Object.hash(now, clock, passed);
}
