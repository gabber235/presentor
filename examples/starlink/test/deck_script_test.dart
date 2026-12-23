import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:starlink/starlink.dart";

void main() {
  final slides = starlinkDeck.slides;

  // Each scene plays on the stage the scene before it left, as in the
  // talk, so its steps are read from the deck played through.
  final play = Playthrough(slides);
  late final scripts = [
    for (var slide = 0; slide < slides.length; slide++) play.steps(slide),
  ];

  test("every slide has a label for the presenter view's strip", () {
    for (final slide in slides) {
      expect(slide.label, isNotNull, reason: "${slide.runtimeType}");
    }
  });

  test("every step carries its narration and a plan", () {
    for (final (number, slide) in slides.indexed) {
      for (final (index, step) in scripts[number].indexed) {
        final where = "${slide.label}, step ${index + 1}";
        expect(step.notes, isNotEmpty, reason: where);
        expect(step.planned, isNotNull, reason: where);
      }
    }
  });

  test("every animated scene exposes distinct actions to Studio", () {
    final keys = <String>{};
    for (final (index, steps) in scripts.indexed) {
      final beats = steps.expand((step) => step.beats);
      if (steps.every((step) => step.duration == Duration.zero)) continue;
      expect(
        beats,
        isNotEmpty,
        reason: "${slides[index].id} needs retimable actions",
      );
      for (final beat in beats) {
        expect(
          keys.add(beat.key),
          isTrue,
          reason: "${beat.key} must identify one action",
        );
        expect(
          beat.length,
          greaterThan(Duration.zero),
          reason: "${beat.key} must have a visible span",
        );
      }
    }
  });

  test("the uplink follows a retimed satellite reveal", () {
    const stage = "FlightSlide/satellite";
    final flight = slides.indexWhere((slide) => slide.id == "FlightSlide");
    final original = scripts[flight].singleWhere((step) => step.key == stage);
    final retimed = Playthrough(
      slides,
      overrides: Overrides({
        StudioSetting.length.on("$stage/reveal"): 3.seconds,
      }),
    ).steps(flight).singleWhere((step) => step.key == stage);
    expect(original.beats.map((b) => (b.key, b.start, b.length)), [
      ("$stage/reveal", Duration.zero, 1800.ms),
      ("$stage/uplink", 1800.ms, 600.ms),
    ], reason: "The original satellite timings should survive the migration");
    expect(
      retimed.beats.last.start,
      3.seconds,
      reason: "The uplink must follow the reveal's new end",
    );
    expect(
      retimed.duration,
      3600.ms,
      reason: "Stretching the reveal should leave the uplink's duration alone",
    );
  });

  test("the plans fit the talk's planned duration", () {
    final planned = [
      for (final steps in scripts)
        for (final step in steps) step.planned!,
    ].fold(Duration.zero, (sum, step) => sum + step);
    expect(planned, lessThanOrEqualTo(starlinkDeck.plannedDuration!));
    expect(
      planned,
      greaterThan(starlinkDeck.plannedDuration! - const Duration(minutes: 1)),
    );
  });

  group("moments a queue or a clock makes by itself", () {
    Iterable<String> heard(String stage, String loop) {
      final slide = slides.indexWhere(
        (slide) => stage.startsWith("${slide.id}/"),
      );
      final step = scripts[slide].singleWhere((step) => step.key == stage);
      return [
        for (final beat in step.beats)
          if (beat.key.startsWith("$stage/$loop#")) beat.key.split("/").last,
      ];
    }

    test("a dropped packet is a beat of the step it falls in", () {
      expect(
        heard("HeadDropSlide/head_drop", "drops"),
        isNotEmpty,
        reason:
            "A film should be able to sound the packet head drop throws out",
      );
      expect(heard("HeadDropSlide/head_drop", "drops").toSet(), {
        "fall",
      }, reason: "Every drop should be the same kind of beat");
    });

    test("the clock's sweep passes its first mark on a beat", () {
      expect(
        heard("ReconfigurationSlide/clock", "reconfigurations"),
        contains("pass"),
        reason: "A mark the hand passes should be able to tick",
      );
    });

    test("the four clock marks follow the score one second apart", () {
      final clock = scripts
          .expand((steps) => steps)
          .singleWhere((step) => step.key == "ReconfigurationSlide/clock");
      final passes = clock.beats
          .where((beat) => beat.key.endsWith("/pass"))
          .toList();
      expect(
        passes,
        hasLength(4),
        reason: "Each beep should have one crossing",
      );
      for (final (index, beat) in passes.indexed) {
        expect(
          (beat.start - (1084.ms + index.seconds)).abs(),
          lessThanOrEqualTo(17.ms),
          reason:
              "Crossing ${index + 1} should be within one frame of its beep",
        );
      }
    });
  });
}
