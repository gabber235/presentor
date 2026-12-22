import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What [steps], the stages of a chapter played with [before], come to with
/// [after], worked out from their times alone: stages held or beats that
/// last or wait longer or shorter push back what comes after them.
///
/// It costs no play, so it can follow a drag. A changed hold comes out as a
/// play does. A changed beat is taken to move what starts where it ended;
/// what else the script makes of it, only a play tells.
List<ScriptStep> forecastSteps(
  List<ScriptStep> steps, {
  required Overrides before,
  required Overrides after,
  required StagePacing pacing,
}) {
  if (before == after) return steps;
  var shift = 0;
  final forecast = <ScriptStep>[];
  for (final step in steps) {
    final next = _forecast(step, shift, before, after, pacing);
    shift += next.lengthFrames - step.lengthFrames;
    forecast.add(next);
  }
  return forecast;
}

/// A beat that ends [by] later than it did for its own wait and length, when
/// it ended at [ended], and whether something waited for that end.
typedef _Stretch = ({Duration ended, Duration by, bool awaited});

ScriptStep _forecast(
  ScriptStep step,
  int shift,
  Overrides before,
  Overrides after,
  StagePacing pacing,
) {
  final exitBeats = step.exit?.beats.length ?? 0;
  final own = step.beats.sublist(0, step.beats.length - exitBeats);
  final stretches = <_Stretch>[
    for (final beat in own)
      if (_lengthOf(beat, before, after) -
              beat.length +
              _waitOf(beat, before, after) -
              beat.wait
          case final by when by != Duration.zero)
        (
          ended: beat.end,
          by: by,
          awaited:
              _meet(beat.end, step.duration) ||
              own.any((other) => _meet(beat.end, other.start - other.wait)),
        ),
  ];
  Duration movedBy(Duration time) => stretches
      .where((s) => s.awaited && (s.ended <= time || _meet(s.ended, time)))
      .fold(Duration.zero, (sum, s) => sum + s.by);

  final beats = [
    for (final beat in own)
      _retimed(beat, before, after, by: movedBy(beat.start - beat.wait)),
  ];
  var rest = step.restFrames;
  if (!listEquals(beats, own)) {
    rest = max(0, rest + Animator.frameOf(movedBy(step.duration)));
    for (final (index, beat) in beats.indexed) {
      final was = own[index];
      if (beat.length == was.length && beat.wait == was.wait) continue;
      rest = max(rest, Animator.frameOf(beat.end));
    }
  }

  final key = step.key;
  final hold = key == null
      ? null
      : after.valueOf<Duration>(StudioSetting.hold, key);
  final length = hold == step.hold && rest == step.restFrames
      ? step.lengthFrames
      : pacing.pressAt(rest: rest, hold: hold, planned: step.planned);
  final later = Animator.timeOf(length) - Animator.timeOf(step.lengthFrames);
  final exit = step.exit;
  final leaves = exit == null
      ? null
      : ScriptExit(
          start: exit.start + later,
          duration: exit.duration,
          notes: [
            for (final note in exit.notes)
              ScriptNote(note.text, at: note.at + later),
          ],
          beats: [
            for (final beat in exit.beats)
              _retimed(beat, before, after, by: later),
          ],
          moves: exit.moves,
        );
  return ScriptStep(
    notes: [
      ...step.notes.take(step.notes.length - (exit?.notes.length ?? 0)),
      ...?leaves?.notes,
    ],
    restFrames: rest,
    planned: step.planned,
    moves: step.moves,
    plants: step.plants,
    payoffs: step.payoffs,
    key: key,
    origin: step.origin,
    startFrame: step.startFrame + shift,
    lengthFrames: length,
    hold: hold,
    beats: [...beats, ...?leaves?.beats],
    exit: leaves,
  );
}

/// Whether [a] and [b] are the same moment, give or take a frame.
bool _meet(Duration a, Duration b) => (a - b).abs() <= Animator.timeOf(1);

Duration _lengthOf(ScriptBeat beat, Overrides before, Overrides after) {
  final was = before.valueOf<Duration>(StudioSetting.length, beat.key);
  final now = after.valueOf<Duration>(StudioSetting.length, beat.key);
  return now == was ? beat.length : now ?? beat.length;
}

Duration _waitOf(ScriptBeat beat, Overrides before, Overrides after) {
  final was = before.valueOf<Duration>(StudioSetting.wait, beat.key);
  final now = after.valueOf<Duration>(StudioSetting.wait, beat.key);
  return now == was ? beat.wait : now ?? Duration.zero;
}

/// [beat] with its times of [after], where what comes before it moved it [by].
ScriptBeat _retimed(
  ScriptBeat beat,
  Overrides before,
  Overrides after, {
  required Duration by,
}) {
  final length = _lengthOf(beat, before, after);
  final wait = _waitOf(beat, before, after);
  Duration markAt(String mark, Duration at) =>
      after.valueOf<Duration>(StudioSetting.at, mark) ??
      (length == beat.length || beat.length == Duration.zero
          ? at
          : at * (length.inMicroseconds / beat.length.inMicroseconds));
  return ScriptBeat(
    key: beat.key,
    start: beat.start + by + wait - beat.wait,
    length: length,
    wait: wait,
    marks: {
      for (final MapEntry(key: mark, value: at) in beat.marks.entries)
        mark: markAt(mark, at),
    },
    sounds: beat.sounds,
  );
}
