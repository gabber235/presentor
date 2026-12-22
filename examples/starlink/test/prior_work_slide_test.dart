import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/question_chips.dart";
import "package:starlink/slides/packet_path_slide.dart";
import "package:starlink/slides/prior_work_slide.dart";

extension on Presentor {
  /// Plays on to presentation time [time] in 10 ms frames.
  void playTo(Duration time) {
    while (elapsed < time) {
      final next = elapsed + 10.ms;
      tick(next < time ? next : time);
    }
  }

  /// Clicks once [seconds] after the last click.
  void clickAfter(int seconds) {
    playTo(elapsed + Duration(seconds: seconds));
    nextStage();
  }

  double read(Signal<double> signal) => signals.read(signal);
}

/// Scene 3 played through, then scene 4 opened.
Presentor _scene() {
  final presentor = Presentor(
    signals: Signals(),
    slides: const [PacketPathSlide(), PriorWorkSlide()],
  )..tick(Duration.zero);
  for (var click = 0; click < 4; click++) {
    presentor.clickAfter(4);
  }
  return presentor;
}

void main() {
  test("scene 4 opens on scene 3's world and sinks it away", () {
    final presentor = _scene();
    expect(presentor.currentSlideIndex, 1);
    expect(presentor.read(pathOpen), 1);
    expect(presentor.read(pathFocus), 1);
    final time = presentor.read(pathTime);
    presentor.playTo(presentor.elapsed + const Duration(seconds: 6));
    expect(presentor.read(priorSink), 1);
    expect(presentor.read(priorDraw), 1);
    expect(presentor.read(priorTitle), 1);
    expect(
      presentor.read(pathTime) - time,
      closeTo(6, 0.2),
      reason: "Scene 3's world moves on while it sinks",
    );
  });

  test("the second is boxed, then zoomed into", () {
    final presentor = _scene()..clickAfter(6);
    presentor.playTo(presentor.elapsed + const Duration(seconds: 1));
    expect(presentor.read(priorBox), 1);
    expect(presentor.read(priorZoom), 0);
    presentor.playTo(presentor.elapsed + const Duration(seconds: 4));
    expect(presentor.read(priorZoom), 1);
  });

  test("each question drops in as it is asked", () {
    final presentor = _scene()
      ..clickAfter(6)
      ..clickAfter(6);
    final asked = presentor.elapsed;
    presentor.playTo(asked + const Duration(seconds: 4));
    expect(presentor.read(priorAsk), 1);
    expect([for (final drop in questionDrops) presentor.read(drop)], [0, 0, 0]);
    presentor.playTo(asked + const Duration(milliseconds: 7700));
    expect([for (final drop in questionDrops) presentor.read(drop)], [1, 1, 0]);
    presentor.playTo(asked + const Duration(seconds: 11));
    for (final drop in questionDrops) {
      expect(presentor.read(drop), 1);
    }
    // Asked in the middle, they then move up into the question row.
    expect(presentor.read(questionSettle), lessThan(1));
    presentor.playTo(asked + const Duration(seconds: 12));
    expect(presentor.read(questionSettle), 1);
  });

  test("each question keeps its own time in the studio", () {
    List<ScriptBeat> asked([Overrides overrides = Overrides.none]) =>
        Playthrough(const [
          PacketPathSlide(),
          PriorWorkSlide(),
        ], overrides: overrides).steps(1).last.beats;
    const stage = "PriorWorkSlide/three_questions";
    expect(
      {for (final beat in asked()) beat.key: beat.start},
      {
        "$stage/step_back": Duration.zero,
        "$stage/first": 4800.ms,
        "$stage/second": 6900.ms,
        "$stage/third": 9.seconds,
        "$stage/settle": 10600.ms,
      },
      reason: "Each question should be a beat at the moment it is asked",
    );
    expect(
      asked(
        Overrides({
          StudioSetting.wait.on("$stage/first"): 1.seconds,
          StudioSetting.wait.on("$stage/second"): 3.seconds,
        }),
      ).map((beat) => beat.start),
      [Duration.zero, 1900.ms, 5600.ms, 7700.ms, 9300.ms],
      reason: "A question should come sooner or later by its wait alone",
    );
  });

  test("going back from every step lands on the step before", () {
    for (var step = 1; step <= 2; step++) {
      final presentor = _scene();
      for (var click = 0; click < step; click++) {
        presentor.clickAfter(6);
      }
      presentor
        ..playTo(presentor.elapsed + const Duration(seconds: 2))
        ..previousStage()
        ..playTo(presentor.elapsed + const Duration(seconds: 6));
      expect(presentor.read(priorSink), 1, reason: "Back from $step");
      expect(presentor.read(priorDraw), 1, reason: "Back from $step");
      expect(presentor.read(questionDrops.first), 0, reason: "Back from $step");
      expect(
        presentor.read(priorZoom),
        step == 1 ? 0 : 1,
        reason: "Back from $step",
      );
    }
  });
}
