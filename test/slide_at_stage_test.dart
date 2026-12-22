import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _label = Signal.constant("unset", debugLabel: "label");

/// Shows "one", "two" and "three" at its three stages and "gone" in the
/// animation that ends it.
class _ThreeStageSlide extends Slide {
  const _ThreeStageSlide();

  @override
  String get id => "_ThreeStageSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_label));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (final label in ["one", "two", "three"]) {
      yield* ref.stage(label, (ref) => ref(_label.set(label)));
    }
    yield* ref(_label.set("gone"));
  }
}

final _ticks = Signal.constant(0.0, debugLabel: "ticks");

/// Shows "first" for two minutes and then "second" for ten seconds, with a
/// count that says how far it is.
class _LongSlide extends Slide {
  const _LongSlide();

  @override
  String get id => "_LongSlide";

  @override
  Widget build(BuildContext context) => Center(child: SignaledText(_label));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("first", (ref) sync* {
      yield* ref(_label.set("first"));
      yield* ref(_ticks(120, 2.minutes));
    });
    yield* ref.stage("second", (ref) sync* {
      yield* ref(_label.set("second"));
      yield* ref(_ticks(130, 10.seconds));
    });
  }
}

class _BrokenSlide extends Slide {
  const _BrokenSlide();

  @override
  String get id => "_BrokenSlide";

  @override
  Widget build(BuildContext context) => throw const FormatException("broken");

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

extension on WidgetTester {
  /// The signals the slide shows.
  Signals get signals =>
      widget<PresentationData>(find.byType(PresentationData)).signals;

  /// Shows [slide] at [stage] until it settled, and returns the stage counts
  /// it reported.
  Future<List<int?>> pumpSlideAtStage(Slide slide, {int? stage}) async {
    final settles = <int?>[];
    await pumpWidget(
      MaterialApp(
        home: SlideAtStage(
          slides: [slide],
          stage: stage,
          onSettled: settles.add,
        ),
      ),
    );
    await pump();
    await pump();
    return settles;
  }

  /// The text the [_ThreeStageSlide] shows.
  String get label => widget<Text>(
    find.descendant(of: find.byType(SignaledText), matching: find.byType(Text)),
  ).data!;

  /// Presents [slide] and presses next [stage] times.
  Future<void> presentAt(Slide slide, int stage) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          key: UniqueKey(),
          slides: [slide],
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await playFrames();
    for (var press = 0; press < stage; press++) {
      await pressKey(LogicalKeyboardKey.arrowRight);
    }
  }

  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await playFrames();
  }

  /// Plays a second of frames, so every animation of a stage has finished.
  Future<void> playFrames() async {
    for (var frame = 0; frame < 60; frame++) {
      await pump(16.ms);
    }
  }
}

void main() {
  testWidgets("shows a slide at the given stage", (tester) async {
    for (final (stage, label) in [(0, "one"), (1, "two"), (2, "three")]) {
      await tester.pumpSlideAtStage(const _ThreeStageSlide(), stage: stage);
      expect(
        tester.label,
        label,
        reason:
            "Stage $stage should show what the slide shows after $stage "
            "presses of next",
      );
    }
  });

  testWidgets("shows the last stage without the animation that ends it", (
    tester,
  ) async {
    final settles = await tester.pumpSlideAtStage(const _ThreeStageSlide());

    expect(
      tester.label,
      "three",
      reason:
          "Without a stage the slide should show every build of its last "
          "stage, not the animation that leads to the next slide",
    );
    expect(settles, [
      3,
    ], reason: "Playing to the end should report the number of stages");
  });

  testWidgets("knows the stage count at whatever stage it stops", (
    tester,
  ) async {
    expect(await tester.pumpSlideAtStage(const _ThreeStageSlide(), stage: 0), [
      3,
    ], reason: "The play of the deck knows how many stages follow");
    expect(
      await tester.pumpSlideAtStage(const _ThreeStageSlide(), stage: 7),
      [3],
      reason:
          "A stage past the end should stop at the last stage and count "
          "the stages on the way",
    );
    expect(
      tester.label,
      "three",
      reason: "A stage past the end should show the last stage",
    );
  });

  testWidgets("settles again when the stage changes", (tester) async {
    final settles = await tester.pumpSlideAtStage(
      const _ThreeStageSlide(),
      stage: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SlideAtStage(
          slides: const [_ThreeStageSlide()],
          stage: 0,
          onSettled: settles.add,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      tester.label,
      "one",
      reason: "Going to an earlier stage should start from fresh signals",
    );
    expect(settles, [3, 3], reason: "Every change of stage should settle once");
  });

  testWidgets("matches a presentation, also after going back a stage", (
    tester,
  ) async {
    for (var stage = 0; stage < 3; stage++) {
      await tester.pumpSlideAtStage(const _ThreeStageSlide(), stage: stage);
      final still = tester.label;

      await tester.presentAt(const _ThreeStageSlide(), stage);
      expect(
        tester.label,
        still,
        reason:
            "Stage $stage should look the same as pressing next $stage "
            "times",
      );

      await tester.presentAt(const _ThreeStageSlide(), stage + 1);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        tester.label,
        still,
        reason:
            "Going back to stage $stage should look the same as the "
            "still of that stage",
      );
    }
  });

  testWidgets("shows its stage from the first frame", (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SlideAtStage(slides: [_ThreeStageSlide()], stage: 1),
      ),
    );

    expect(
      tester.label,
      "two",
      reason:
          "The deck is played to the stage before the slide is built, so "
          "there is no frame to wait for",
    );
  });

  testWidgets("shows one slide in two places at once", (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 200,
              child: SlideAtStage(slides: [_ThreeStageSlide()]),
            ),
            SizedBox(
              width: 400,
              child: SlideAtStage(slides: [_ThreeStageSlide()]),
            ),
          ],
        ),
      ),
    );

    expect(
      tester.takeException(),
      isNull,
      reason:
          "Two copies of a slide lay themselves out apart, so a presenter "
          "view can show the slide next to the audience's copy",
    );
    expect(find.text("three"), findsNWidgets(2));
  });

  testWidgets("shows the error builder when the slide cannot build", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SlideAtStage(
          slides: const [_BrokenSlide()],
          errorBuilder: (context, error) => Text("fallback for $error"),
        ),
      ),
    );

    expect(
      find.text("fallback for FormatException: broken"),
      findsOneWidget,
      reason: "A slide that throws should be replaced by the error builder",
    );
  });

  testWidgets("keeps what it shows while it plays to another time in slices", (
    tester,
  ) async {
    final slides = [const _LongSlide()];
    Future<void> show(int stage, Duration time, {Duration? slice}) =>
        tester.pumpWidget(
          MaterialApp(
            home: SlideAtStage(
              slides: slides,
              stage: stage,
              time: time,
              slice: slice,
            ),
          ),
        );
    Future<void> settle() async {
      for (var frame = 0; frame < 2000; frame++) {
        if (tester.binding.transientCallbackCount == 0) return;
        await tester.pump(16.ms);
      }
    }

    await show(1, 5.seconds);
    expect(tester.label, "second", reason: "It should open at its stage");

    await show(0, 90.seconds, slice: 1.microseconds);
    expect(
      tester.label,
      "second",
      reason: "The slide should not hold up the frame to play to the moment",
    );

    await show(0, 30.seconds, slice: 1.microseconds);
    await settle();
    expect(
      tester.label,
      "first",
      reason: "It should show the moment asked for once it got there",
    );
    final sliced = tester.signals.read(_ticks);

    await tester.pumpWidget(const SizedBox());
    await show(0, 30.seconds);
    expect(
      sliced,
      tester.signals.read(_ticks),
      reason: "The last moment asked for should win, as if shown at once",
    );
  });
}
