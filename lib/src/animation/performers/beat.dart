import "dart:math" as math;

import "package:presentor/presentor.dart";

/// Makes what a beat plays, given how long the beat lasts.
typedef BeatBody = Choreographer Function(Duration time);

/// Beat blocks from an animation script.
extension BeatExtension on AnimationRef {
  /// The beat [name]: [body], given the beat's length, plays for exactly
  /// that long. See [Beat].
  ///
  /// ```dart
  /// yield* ref.beat("climb", 1.2.seconds, (time) => rocket.moveTo(orbit, time));
  /// ```
  BeatPerformerFactory beat(
    String name,
    Duration length,
    BeatBody body, {
    Map<String, double> marks = const {},
  }) => Beat(name, length, body, marks: marks).generate(this);
}

/// A named stretch of time: [body], given the beat's length, plays for
/// exactly that long.
///
/// The beat hands its length to [body] and ends at that length, so what
/// comes after it starts on time. A move in [body] that takes longer plays
/// on beside the script; threads and loops it starts keep steady time.
///
/// Its key is its [name] in the scope it is made in, such as
/// `Launch/liftoff/climb` in the stage `liftoff` of the slide `Launch`, or
/// `Launch/liftoff/orbit#2/climb` in the second round of the named loop
/// `orbit` ([LoopPerformerExtension.loop]). A [Timing] retimes it by that
/// key; reaching the same key twice in one play throws a [StateError]. A
/// beat made where there is no scope, such as in the behaviour of an
/// actor or a loop without a name, has no key: it plays the times of its
/// code and is not listed in [ScriptStep.beats].
///
/// [marks] name moments of the beat as a share of its length in code,
/// such as `{"arrive": 0.42}`; their keys are the beat's key, `@` and the
/// mark's name. When a [Timing] moves a mark to another time, the beat
/// plays its whole [body] on a bent clock: a monotone cubic through the
/// start, every mark and the end, so the moment of [body] at the mark's
/// share plays at the mark's new time, the speed never jumps, and nothing
/// in [body] needs to change.
///
/// A beat works anywhere a [Choreographer] does, such as in a sequence or
/// a simulation:
///
/// ```dart
/// [Beat("drop", 300.ms, (time) => ball.y(floor, time)), bounce].sequence();
/// ```
class Beat extends Choreographer {
  /// Creates the beat [name] of [length] that plays [body].
  Beat(this.name, this.length, this.body, {this.marks = const {}}) {
    if (length <= Duration.zero) {
      throw ArgumentError.value(length, "length", "A beat must take time");
    }
    for (final MapEntry(key: mark, value: share) in marks.entries) {
      if (share > 0 && share < 1) continue;
      throw ArgumentError.value(
        share,
        "marks",
        'The mark "$mark" must lie inside its beat, between 0 and 1',
      );
    }
  }

  /// The name of the beat in its scope.
  final String name;

  /// How long the beat lasts in code.
  final Duration length;

  /// Makes what the beat plays, given how long the beat lasts.
  final BeatBody body;

  /// Named moments of the beat, as a share of its length in code.
  final Map<String, double> marks;

  @override
  BeatPerformerFactory generate(AnimationRef ref) {
    final scope = ref.animator.scope;
    return BeatPerformerFactory._(
      ref,
      this,
      scope == null ? null : Animator.scopedName(scope, name),
    );
  }
}

/// Plays a [Beat]. Made by [Beat.generate] and [BeatExtension.beat].
class BeatPerformerFactory extends PerformerFactory {
  const BeatPerformerFactory._(this._ref, this._beat, this._key);

  final AnimationRef _ref;
  final Beat _beat;
  final String? _key;

  @override
  Iterator<Performer> get iterator => _BeatSteps(_ref, _beat, _key);
}

/// Starts the body of a beat as a thread of its own, then waits for the
/// beat's length.
class _BeatSteps implements TimedPerformer {
  _BeatSteps(this.ref, this.beat, this.key);

  final AnimationRef ref;
  final Beat beat;
  final String? key;

  Duration? _start;

  /// The thread that plays the body and how long the beat lasts, once the
  /// beat has started.
  ({Performer body, Duration length})? _begun;
  WaitPerformer? _wait;

  AnimatorTime get _time => ref.animator.animatorTime;

  @override
  Performer get current =>
      _wait == null ? _begun!.body : const EmptyPerformer();

  @override
  Duration? get finishedAt => _wait?.finishedAt;

  @override
  void startAt(Duration start) => _start ??= start;

  @override
  bool moveNext() {
    if (_wait case final wait?) return wait.moveNext();
    if (_begun case (body: _, :final length)) {
      final wait = WaitPerformer(animatorTime: _time, duration: length)
        ..startAt(_start!);
      _wait = wait;
      return wait.moveNext();
    }

    final start = _start ??= _time.nextStart;
    _begun = _begin();
    // Starting the body takes no time: the wait starts in the same tick.
    _time.endedAt(start);
    return true;
  }

  /// Works out the beat's times, records it, and makes the thread that
  /// plays its body.
  ({Performer body, Duration length}) _begin() {
    final key = this.key;
    final timing = ref.signals.timing;
    final length = key == null ? beat.length : timing.beats[key] ?? beat.length;
    if (length <= Duration.zero) {
      throw ArgumentError.value(length, key, "A beat must take time");
    }

    final knots = <({double at, double share})>[];
    final marks = <String, Duration>{};
    var bent = false;
    for (final MapEntry(key: mark, value: share) in beat.marks.entries) {
      final markKey = key == null ? null : "$key@$mark";
      final moved = markKey == null ? null : timing.marks[markKey];
      final at = moved ?? length * share;
      if (moved != null) {
        bent = true;
        if (moved <= Duration.zero || moved >= length) {
          throw ArgumentError.value(
            moved,
            markKey,
            "A mark must lie inside its beat of $length",
          );
        }
      }
      if (markKey != null) marks[markKey] = at;
      knots.add((at: at.inMicroseconds / length.inMicroseconds, share: share));
    }
    if (key != null) ref.animator.beginBeat(key, length: length, marks: marks);

    final made = beat.body(length).generate(ref);
    final body = made is PerformerFactory
        ? made
        : SequencePerformerFactory(performers: [made]);
    return (
      body: bent ? _BentFactory(_time, body, _Bend(knots, key!), length) : body,
      length: length,
    );
  }
}

/// Plays [body] on a clock bent by [bend] over [length].
class _BentFactory extends PerformerFactory {
  const _BentFactory(this.time, this.body, this.bend, this.span);

  final AnimatorTime time;
  final PerformerFactory body;
  final _Bend bend;
  final Duration span;

  @override
  Iterator<Performer> get iterator =>
      _BentSteps(time, body.iterator, bend, span);
}

class _BentSteps implements TimedPerformer {
  _BentSteps(this.time, this.steps, this.bend, this.length);

  final AnimatorTime time;
  final Iterator<Performer> steps;
  final _Bend bend;
  final Duration length;

  Duration? _start;

  Duration _map(Duration moment, double Function(double) map) {
    final start = _start!;
    final share = (moment - start).inMicroseconds / length.inMicroseconds;
    if (share <= 0 || share >= 1) return moment;
    return start +
        Duration(microseconds: (map(share) * length.inMicroseconds).round());
  }

  Duration _toBent(Duration moment) => _map(moment, bend.at);
  Duration _toSteady(Duration moment) => _map(moment, bend.inverse);

  @override
  Performer get current => steps.current;

  @override
  Duration? get finishedAt {
    final steps = this.steps;
    final end = steps is TimedPerformer ? steps.finishedAt : null;
    return end == null ? null : _toSteady(end);
  }

  @override
  void startAt(Duration start) {
    _start ??= start;
    final steps = this.steps;
    if (steps is TimedPerformer) steps.startAt(start);
  }

  @override
  bool moveNext() {
    _start ??= time.nextStart;
    return time.playBent(
      toBent: _toBent,
      toSteady: _toSteady,
      body: steps.moveNext,
    );
  }
}

/// A monotone cubic from the clock of a beat to the beat's own time, both
/// as a share of its length: through (0, 0), every knot and (1, 1).
///
/// Its slopes follow Fritsch and Carlson, so it never runs backwards and
/// its speed has no corner; at both ends it keeps the steady speed of 1
/// where the knots leave room for it.
class _Bend {
  _Bend(Iterable<({double at, double share})> knots, String key) {
    final sorted = knots.toList()..sort((a, b) => a.share.compareTo(b.share));
    _x = [0, for (final knot in sorted) knot.at, 1];
    _y = [0, for (final knot in sorted) knot.share, 1];
    for (var index = 1; index < _x.length; index++) {
      if (_x[index] > _x[index - 1]) continue;
      throw ArgumentError(
        "The marks of $key must keep their order inside the beat",
      );
    }
    final count = _x.length;
    final slopes = [
      for (var index = 0; index < count - 1; index++)
        (_y[index + 1] - _y[index]) / (_x[index + 1] - _x[index]),
    ];
    _m = List.filled(count, 1);
    for (var index = 1; index < count - 1; index++) {
      final before = _x[index] - _x[index - 1];
      final after = _x[index + 1] - _x[index];
      final w1 = 2 * after + before;
      final w2 = after + 2 * before;
      _m[index] = (w1 + w2) / (w1 / slopes[index - 1] + w2 / slopes[index]);
    }
    for (var index = 0; index < count - 1; index++) {
      final slope = slopes[index];
      final alpha = _m[index] / slope;
      final beta = _m[index + 1] / slope;
      final size = alpha * alpha + beta * beta;
      if (size <= 9) continue;
      final tau = 3 / math.sqrt(size);
      _m[index] = tau * alpha * slope;
      _m[index + 1] = tau * beta * slope;
    }
  }

  late final List<double> _x;
  late final List<double> _y;
  late final List<double> _m;

  /// The beat's own time at [clock], both as a share of its length.
  double at(double clock) {
    if (clock <= 0 || clock >= 1) return clock;
    var index = 0;
    while (_x[index + 1] < clock) {
      index++;
    }
    final width = _x[index + 1] - _x[index];
    final rise = _y[index + 1] - _y[index];
    final slope = rise / width;
    final curve = Hermite(_m[index] / slope, _m[index + 1] / slope);
    return _y[index] + rise * curve.transform((clock - _x[index]) / width);
  }

  /// The clock at which the beat's own time is [time], both as a share of
  /// its length: the inverse of [at].
  double inverse(double time) {
    if (time <= 0 || time >= 1) return time;
    var low = 0.0;
    var high = 1.0;
    for (var step = 0; step < 50; step++) {
      final middle = (low + high) / 2;
      if (at(middle) < time) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return (low + high) / 2;
  }
}
