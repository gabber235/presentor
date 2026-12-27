import "dart:math" as math;

import "package:presentor/presentor.dart";
import "package:presentor/src/script/script.dart" show momentAt;

/// Makes what a beat plays, given how long the beat lasts.
typedef BeatBody = Script Function(Duration time);

/// Beat blocks from an animation script.
extension BeatExtension on AnimationRef {
  /// Names a fixed script and its attached points for editing in Studio.
  Script named(Script script, String name) {
    ScriptKey.check(name, "script name");
    final host = script is AttachedScript ? script.host : script;
    final span = host.duration;
    if (span == null || span <= Duration.zero) {
      return contextual((ref) {
        ref.animator.claim(ref.keyOf(name));
        return script;
      });
    }
    return Beat(
      name,
      span,
      script.lasting,
      followBody: true,
      marks: {
        if (script is AttachedScript)
          for (final point in script.points)
            if (point.name case final label?
                when point.progress > 0 && point.progress < 1)
              label: point.progress,
      },
    );
  }

  /// The beat [name]: [body], given the beat's length, plays for exactly
  /// that long, after a [wait], hitting the sound kinds of [sounds]. See
  /// [Beat].
  ///
  /// ```dart
  /// yield ref.beat("climb", 1.2.seconds, (time) => rocket.moveTo(orbit, time));
  /// yield ref.beat("swoosh", 600.ms, (time) => card.x(1, time), sounds: [Sounds.whoosh]);
  /// ```
  Script beat(
    String name,
    Duration length,
    BeatBody body, {
    Duration wait = Duration.zero,
    Map<String, double> marks = const {},
    List<SoundHit> sounds = const [],
  }) => Beat(name, length, body, wait: wait, marks: marks, sounds: sounds);
}

/// A named stretch of time: [body], given the beat's length, plays for
/// exactly that long.
///
/// The beat hands its length to [body] and ends at that length, so what
/// comes after it starts on time. A move in [body] that takes longer plays
/// on beside the script; threads and loops it starts keep steady time.
///
/// Its key is its [name] in the scope of the ref it is made with
/// ([AnimationRef.scope]), such as `Launch/liftoff/climb` in the stage
/// `liftoff` of the slide `Launch`, `Launch/liftoff/orbit#2/climb` in the
/// second round of the named loop `orbit` ([StageExtension.loop]),
/// or `@queue/drop#4/fall` in the behaviour of the actor `queue`
/// ([Actor.behaviour]). A [Overrides] retimes it by that key; reaching the
/// same key twice in one play throws a [StateError]. A beat made through a
/// ref without a scope has no key: it plays the times of its code and is
/// not listed in [ScriptStep.beats].
///
/// With a [wait] the beat starts that long after the script reaches it: the
/// stage goes on as it was, and the beat, its cues and all that comes after
/// it follow later. A [Overrides] sets it too ([StudioSetting.wait]), so
/// give a pause before a beat as its wait rather than as a wait of the
/// script: only then can the studio also make it shorter.
///
/// [marks] name moments of the beat as a share of its length in code,
/// such as `{"arrive": 0.42}`; their keys are the beat's key, `@` and the
/// mark's name. When a [Overrides] moves a mark to another time, the beat
/// plays its whole [body] on a bent clock: a monotone cubic through the
/// start, every mark and the end, so the moment of [body] at the mark's
/// share plays at the mark's new time, the speed never jumps, and nothing
/// in [body] needs to change.
///
/// The beat cues its start, each of its marks and its end
/// ([Presentor.addCueListener]), its end under the reserved mark `end`
/// ([ScriptKey.end]), so a clip of the studio may play at any of them.
///
/// [sounds] names the sound kinds the beat hits ([SoundKind]), each at its
/// start, a mark ([SoundKind.at]) or its end ([SoundKind.atEnd]), one kind
/// to a moment. Each is a clip declared in code on the pick track, keyed
/// by the cue it plays at ([SoundHit.keyIn]): the studio and a film play
/// it as a pick of the kind's group in the folder's sound library
/// ([placeClips]), and a row of the pick track on that key overrides it as
/// any setting; presenting live plays it once the presenter turns the
/// sound on. A moved mark moves its sounds along.
///
/// A beat works anywhere a [Script] does, such as in a sequence or
/// a simulation:
///
/// ```dart
/// [Beat("drop", 300.ms, (time) => ball.y(floor, time)), bounce].sequence();
/// ```
class Beat extends ContextScript {
  /// Creates the beat [name] of [length] that plays [body].
  ///
  /// Throws an [ArgumentError] for a sound at a mark the beat does not
  /// have, two sounds at one moment, a mark named `end`, no length and a
  /// negative [wait], and a
  /// [FormatException] for a kind with no name of one word.
  Beat(
    this.name,
    this.length,
    this.body, {
    this.wait = Duration.zero,
    this.followBody = false,
    this.marks = const {},
    this.sounds = const [],
  }) {
    ScriptKey.check(name, "beat name");
    for (final mark in marks.keys) {
      ScriptKey.check(mark, "mark name");
      if (mark != ScriptKey.endMark) continue;
      throw ArgumentError.value(
        mark,
        "marks",
        'The beat "$name" names a mark "${ScriptKey.endMark}", which is the '
            "name of its end; give the mark another name",
      );
    }
    final hits = <String, SoundKind>{};
    for (final sound in sounds) {
      SoundKind.check(sound.kind.name);
      if (sound.mark case final mark? when !marks.containsKey(mark)) {
        throw ArgumentError.value(
          mark,
          "sounds",
          'The sound ${sound.kind.name} of the beat "$name" hits the mark '
              '"$mark", which the beat does not have; its marks are '
              "${marks.isEmpty ? "none" : marks.keys.join(", ")}",
        );
      }
      final at = sound.keyIn(name);
      final other = hits.putIfAbsent(at, () => sound.kind);
      if (other == sound.kind && other.importance == sound.kind.importance) {
        continue;
      }
      throw ArgumentError.value(
        sound.kind.name,
        "sounds",
        other == sound.kind
            ? 'The beat "$name" hits ${other.name} at $at as both '
                  "${other.importance.name} and ${sound.kind.importance.name}; "
                  "give the kind one importance"
            : 'The beat "$name" hits both ${other.name} and '
                  "${sound.kind.name} at $at; give each moment one sound",
      );
    }
    if (length <= Duration.zero) {
      throw ArgumentError.value(length, "length", "A beat must take time");
    }
    _checkWait(wait, "wait");
    for (final MapEntry(key: mark, value: share) in marks.entries) {
      if (share > 0 && share < 1) continue;
      throw ArgumentError.value(
        share,
        "marks",
        'The mark "$mark" of the beat "$name" must lie inside its beat, '
            "between 0 and 1",
      );
    }
    final byShare = <double, String>{};
    for (final MapEntry(key: mark, value: share) in marks.entries) {
      final other = byShare.putIfAbsent(share, () => mark);
      if (other == mark) continue;
      throw ArgumentError.value(
        share,
        "marks",
        'The marks "$other" and "$mark" of the beat "$name" lie at the same '
            "share; give each mark a moment of its own",
      );
    }
  }

  /// The name of the beat in its scope.
  final String name;

  /// How long the beat lasts in code.
  final Duration length;

  /// How long the beat waits in code before it starts.
  final Duration wait;

  /// Makes what the beat plays, given how long the beat lasts.
  final BeatBody body;

  /// Whether attached scripts keep this step open until they finish.
  final bool followBody;

  static void _checkWait(Duration wait, String name) {
    if (!wait.isNegative) return;
    throw ArgumentError.value(
      wait,
      name,
      "A beat cannot wait less than nothing",
    );
  }

  /// Named moments of the beat, as a share of its length in code.
  final Map<String, double> marks;

  /// The sound kinds the beat hits, each at its start, a mark or its end.
  final List<SoundHit> sounds;

  @override
  Script resolve(AnimationRef ref) {
    final key = ref.keyOf(name);
    final lead =
        ref.signals.overrides.valueOf<Duration>(StudioSetting.wait, key) ??
        wait;
    _checkWait(lead, key);
    return contextual((_) => _begin(ref, key, lead)).delayed(lead);
  }

  Script _begin(AnimationRef ref, String key, Duration lead) {
    final overrides = ref.signals.overrides;
    final length =
        overrides.valueOf<Duration>(StudioSetting.length, key) ?? this.length;
    if (length <= Duration.zero) {
      throw ArgumentError.value(length, key, "A beat must take time");
    }

    final knots = <_Knot>[];
    final marks = <String, Duration>{};
    var bent = false;
    for (final MapEntry(key: mark, value: share) in this.marks.entries) {
      final markKey = ScriptKey.mark(key, mark);
      final moved = overrides.valueOf<Duration>(StudioSetting.at, markKey);
      if (moved != null && (moved <= Duration.zero || moved >= length)) {
        throw ArgumentError.value(
          moved,
          markKey,
          'The mark "$mark" of the beat $key must lie inside its beat of '
          "$length",
        );
      }
      bent |= moved != null;
      final at = moved ?? length * share;
      marks[markKey] = at;
      knots.add((
        name: mark,
        time: at,
        at: at.inMicroseconds / length.inMicroseconds,
        share: share,
      ));
    }
    final cut = ref.animator.beginBeat(
      key,
      length: length,
      wait: lead,
      marks: marks,
      sounds: {for (final sound in sounds) sound.keyIn(key): sound.kind},
    );

    final motion = body(length);
    final bend = bent ? _Bend(knots, key) : null;
    Duration map(Duration time, double Function(double) translate) {
      if (time <= Duration.zero || time >= length) return time;
      return momentAt(
        length,
        translate(time.inMicroseconds / length.inMicroseconds),
      );
    }

    final scoped = ScopedScript(
      ref,
      motion,
      local: bend == null ? null : (time) => map(time, bend.at),
      outer: bend == null ? null : (time) => map(time, bend.inverse),
    );
    return ScopedScript(
      ref,
      scoped,
      span: followBody ? null : length,
      onCut: cut,
    );
  }
}

typedef _Knot = ({String name, Duration time, double at, double share});

class _Bend {
  _Bend(Iterable<_Knot> knots, String key) {
    final sorted = knots.toList()..sort((a, b) => a.share.compareTo(b.share));
    for (var index = 1; index < sorted.length; index++) {
      final (earlier, later) = (sorted[index - 1], sorted[index]);
      if (later.at > earlier.at) continue;
      throw ArgumentError(
        'The mark "${later.name}" of the beat $key lies at ${later.time}, '
        'not after the mark "${earlier.name}" at ${earlier.time}; the marks '
        "of a beat must keep their order",
      );
    }
    _x = [0, for (final knot in sorted) knot.at, 1];
    _y = [0, for (final knot in sorted) knot.share, 1];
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
