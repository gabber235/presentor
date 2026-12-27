import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What [steps], the stages of a chapter played with [before], come to with
/// [after], worked out from their times alone: stages held or beats that
/// last or wait longer or shorter push back what comes after them.
///
/// It costs no play, so it can follow a drag. A changed hold comes out as a
/// play does. A changed speed plays all that moves in its stage faster or
/// slower. A changed beat is taken to move what starts where it ended;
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
  final speed = _speedOf(step, before, after);
  final faster = speed / step.speed;
  final rested = step.duration * (1 / faster);
  Duration paced(Duration time) => time <= step.duration
      ? time * (1 / faster)
      : time - step.duration + rested;
  final own = [
    for (final beat in step.beats.sublist(0, step.beats.length - exitBeats))
      if (faster == 1)
        beat
      else
        _paced(beat, start: paced(beat.start), faster: faster),
  ];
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
              _meet(beat.end, rested) ||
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
  var rest = faster == 1 ? step.restFrames : Animator.frameOf(rested);
  if (!listEquals(beats, own)) {
    rest = max(0, rest + Animator.frameOf(movedBy(rested)));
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
    speed: speed,
    beats: [...beats, ...?leaves?.beats],
    exit: leaves,
  );
}

double _speedOf(ScriptStep step, Overrides before, Overrides after) {
  final key = step.key;
  if (key == null) return step.speed;
  final was = before.valueOf<double>(StudioSetting.speed, key);
  final now = after.valueOf<double>(StudioSetting.speed, key);
  return now == was ? step.speed : now ?? 1;
}

/// [beat] played [faster] times as fast as it was, from [start].
ScriptBeat _paced(
  ScriptBeat beat, {
  required Duration start,
  required double faster,
}) => ScriptBeat(
  key: beat.key,
  cut: beat.cut,
  start: start,
  length: beat.length * (1 / faster),
  wait: beat.wait * (1 / faster),
  marks: beat.marks.map((mark, at) => MapEntry(mark, at * (1 / faster))),
  sounds: beat.sounds,
  speed: beat.speed * faster,
);

/// Whether [a] and [b] are the same moment, give or take a frame.
bool _meet(Duration a, Duration b) => (a - b).abs() <= Animator.timeOf(1);

Duration _lengthOf(ScriptBeat beat, Overrides before, Overrides after) {
  final was = before.valueOf<Duration>(StudioSetting.length, beat.key);
  final now = after.valueOf<Duration>(StudioSetting.length, beat.key);
  if (now == was || now == null) return beat.length;
  return now * (1 / beat.speed);
}

Duration _waitOf(ScriptBeat beat, Overrides before, Overrides after) {
  final was = before.valueOf<Duration>(StudioSetting.wait, beat.key);
  final now = after.valueOf<Duration>(StudioSetting.wait, beat.key);
  if (now == was || now == null) return beat.wait;
  return now * (1 / beat.speed);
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
  Duration markAt(String mark, Duration at) {
    final set = after.valueOf<Duration>(StudioSetting.at, mark);
    if (set != null) return set * (1 / beat.speed);
    if (length == beat.length || beat.length == Duration.zero) return at;
    return at * (length.inMicroseconds / beat.length.inMicroseconds);
  }

  return ScriptBeat(
    key: beat.key,
    cut: beat.cut,
    start: beat.start + by + wait - beat.wait,
    length: length,
    wait: wait,
    marks: {
      for (final MapEntry(key: mark, value: at) in beat.marks.entries)
        mark: markAt(mark, at),
    },
    sounds: beat.sounds,
    speed: beat.speed,
  );
}
