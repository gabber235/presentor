import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:starlink/queue/far_queues.dart";
import "package:starlink/starlink.dart";

final _slides = starlinkDeck.slides;

/// Scenes 11 to 13: the reconfiguration queue counts packets, its
/// stopwatch and the reconfiguration clock keep running through all three.
const _scenes = [10, 11, 12];

/// How long the presenter talks past the rest of every stage, as a film
/// looks past it.
const _hold = Duration(seconds: 1);

/// What must never go back while the talk plays on: the highest packet
/// number in the downlink queue and every clock that keeps running.
Map<String, num> _counters(Signals signals) {
  final values = <String, num>{};
  for (final MapEntry(key: signal, :value) in signals.debugValues.entries) {
    final label = signal.debugLabel;
    if (label == null || value is! num) continue;
    if (RegExp(r"^rc_dl_sprite_\d+_packet$").hasMatch(label)) {
      final highest = values["rc_dl highest packet"] ?? 0;
      if (value > highest) values["rc_dl highest packet"] = value;
    } else if (const {"rc_dl_stopwatch", "rc_time"}.contains(label)) {
      values[label] = value;
    }
  }
  return values;
}

/// Fails when a counter in [now] is lower than it was in [last].
void _expectOnward(Map<String, num> last, Map<String, num> now, String where) {
  for (final MapEntry(key: label, value: before) in last.entries) {
    final after = now[label];
    if (after == null) continue;
    expect(
      after,
      greaterThanOrEqualTo(before),
      reason: "$label went back from $before to $after at $where",
    );
  }
}

/// Whether the rail of the upload queue shows at the moment [take] shows:
/// the near queue's, or the far one's that takes over from it.
bool _uploadRailShows(Take take) => take.frame().shapes.any(
  (shape) => {
    "${nearUplink.name} rail",
    "${farUplink.name} rail",
  }.contains(shape.label),
);

void main() {
  testWidgets("the upload rail shows on every frame as scene 8 takes the "
      "uplink over from scene 7", (tester) async {
    // Scene 8 hands the near uplink to the far one half a second in, while
    // the rest of scene 7 still fades out.
    final take = await tester.take(starlinkDeck, 7);
    final missing = <Duration>[];
    for (
      var time = Duration.zero;
      time <= 1.seconds;
      time = Animator.frameAfter(time)
    ) {
      await take.seek(stage: 0, time: Animator.onFrame(time));
      if (!_uploadRailShows(take)) missing.add(take.time);
    }
    expect(
      missing,
      isEmpty,
      reason: "The upload rail went missing at these moments",
    );
  });

  test("a film of scenes 11 to 13 never shows a count or a clock go back", () {
    final play = Playthrough(
      _slides,
      pacing: const StagePacing.afterRest(_hold),
    );
    final presentor = Presentor(
      signals: Signals(),
      slides: _slides,
      playthrough: play,
    );
    addTearDown(presentor.dispose);

    var last = <String, num>{};
    for (final slide in _scenes) {
      for (final (stage, step) in play.steps(slide).indexed) {
        for (
          var time = Duration.zero;
          time <= step.duration + _hold &&
              Animator.onFrame(time) <= step.length;
          time += 100.ms
        ) {
          presentor.jumpTo(
            PresentationPosition(slide, stage),
            time: Animator.onFrame(time),
          );
          final now = _counters(presentor.signals);
          _expectOnward(
            last,
            now,
            "scene ${slide + 1} stage ${stage + 1}, ${Animator.onFrame(time)}",
          );
          last = now;
        }
      }
    }
  });

  test("a presenter who talks over every stage of scenes 11 to 13 never sees "
      "a count or a clock go back", () {
    // The play the presenter starts from talks as long, so its steps animate
    // as long as they do for this presenter.
    final play = Playthrough(
      _slides,
      pacing: const StagePacing.afterRest(_hold),
    );
    final presentor = Presentor(
      signals: Signals(),
      slides: _slides,
      start: PresentationPosition(_scenes.first),
      playthrough: play,
    );
    addTearDown(presentor.dispose);
    final steps = [for (final slide in _scenes) ...play.steps(slide)];

    var last = _counters(presentor.signals);
    for (final (index, step) in steps.indexed) {
      final pressAt = presentor.elapsed + step.duration + _hold;
      while (presentor.elapsed < pressAt) {
        final next = Animator.frameAfter(presentor.elapsed);
        presentor.tick(next < pressAt ? next : pressAt);
        final now = _counters(presentor.signals);
        _expectOnward(last, now, "step ${index + 1} at ${presentor.elapsed}");
        last = now;
      }
      presentor.nextStage();
      final now = _counters(presentor.signals);
      _expectOnward(last, now, "the press after step ${index + 1}");
      last = now;
    }
  });
}
