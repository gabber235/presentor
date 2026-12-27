import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _progress = Signal.constant(0.0, debugLabel: "progress");

/// Moves progress to 1 over a second in the first stage and to 2 over two
/// seconds in the second.
Iterable<Script> _twoStages(AnimationRef ref) sync* {
  yield ref.stage("one", (ref) sync* {
    yield _progress(1, 1.seconds);
  });
  yield ref.stage("two", (ref) sync* {
    yield _progress(2, 2.seconds);
  });
}

class _TwoStageSlide extends Slide {
  const _TwoStageSlide({this.id = "_TwoStageSlide"});

  @override
  final String id;

  @override
  Iterable<Script> script(AnimationRef ref) => _twoStages(ref);

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Center(child: Text("at ${ref.watch(_progress).toStringAsFixed(2)}")),
  );
}

extension on AnimationHarness {
  /// Plays the first stage to its end and presses next.
  void reachSecondStage() {
    run(2.seconds);
    animator.nextStage(ref);
  }
}

void main() {
  group("seek", () {
    test("shows the first stage at the picked moment", () {
      final harness = AnimationHarness(_twoStages)..run(2.seconds);

      harness.animator.seek(harness.ref, stage: 0, time: 0.ms);
      expect(
        harness.read(_progress),
        0,
        reason: "The start of the first stage should show the start value",
      );

      harness.animator.seek(harness.ref, stage: 0, time: 500.ms);
      expect(
        harness.read(_progress),
        allOf(greaterThan(0), lessThan(1)),
        reason: "Halfway through the first stage should be between values",
      );
      expect(
        harness.animator.stageTime,
        500.ms,
        reason: "The stage time should be the picked moment",
      );
    });

    test("starts a later stage after the earlier ones finished", () {
      final harness = AnimationHarness(_twoStages)..reachSecondStage();

      harness.animator.seek(harness.ref, stage: 1, time: Duration.zero);
      expect(
        harness.read(_progress),
        1,
        reason: "The second stage should start where the first one ended",
      );

      harness.animator.seek(harness.ref, stage: 1, time: 5.seconds);
      expect(
        harness.read(_progress),
        2,
        reason: "Seeking past the end should show the end of the stage",
      );
      expect(
        harness.animator.stage,
        1,
        reason: "Seeking should stay on the stage it was asked for",
      );
    });

    test("plays loops on past the moment the stage waits", () {
      final ticks = Signal.constant(0, debugLabel: "ticks");
      final harness = AnimationHarness((ref) sync* {
        yield ref.stage("one", (ref) sync* {
          yield fork(
            ref.loopScript("tick", (ref) sync* {
              yield wait(100.ms);
              ref.update(ticks, (count) => count + 1);
            }),
          );
        });
      });

      harness.animator.seek(harness.ref, stage: 0, time: 1.seconds);
      expect(
        harness.read(ticks),
        inInclusiveRange(9, 10),
        reason:
            "A loop in the background keeps playing while the stage waits, "
            "so a second into the stage it has ticked about ten times",
      );
    });

    test("plays on from the picked moment", () {
      final harness = AnimationHarness(_twoStages);
      harness.animator.seek(harness.ref, stage: 0, time: 500.ms);

      harness.run(1.seconds);
      expect(
        harness.read(_progress),
        1,
        reason: "After a seek the stage should keep playing to its end",
      );
    });

    test("playing on shows what seeking shows", () {
      final played = AnimationHarness(_twoStages)..reachSecondStage();
      played.animator.seek(played.ref, stage: 1, time: 130.ms);
      for (var time = 170.ms; time <= 1300.ms; time += 70.ms) {
        played.animator.playOn(played.ref, time);
      }
      final sought = AnimationHarness(_twoStages)..reachSecondStage();
      sought.animator.seek(sought.ref, stage: 1, time: 1290.ms);

      expect(
        (played.read(_progress), played.animator.stageTime),
        (sought.read(_progress), sought.animator.stageTime),
        reason:
            "Playing on from an earlier moment should reach the same moment "
            "as playing again from the start",
      );
    });
  });

  test("finishStage measures how long a stage plays", () {
    final harness = AnimationHarness(_twoStages)..reachSecondStage();
    harness.animator.seek(harness.ref, stage: 1, time: Duration.zero);

    expect(
      harness.animator.finishStage(harness.ref).inMilliseconds,
      closeTo(2000, 17),
      reason: "The second stage tweens for two seconds before it waits",
    );
  });

  group("debug HUD", () {
    Future<void> pumpDeck(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1600, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Presentation(
            slides: [
              _TwoStageSlide(id: "first"),
              _TwoStageSlide(id: "second"),
            ],
            positionMemory: PositionMemory.none,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(2.seconds);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
    }

    testWidgets("H shows where the presentation is and its signals", (
      tester,
    ) async {
      await pumpDeck(tester);

      for (final text in ["Slide 1 of 2", "Stage 1 of 2"]) {
        expect(
          find.textContaining(text, findRichText: true),
          findsOneWidget,
          reason: "The HUD should show \"$text\"",
        );
      }
      expect(
        find.textContaining(RegExp(r"^1\.0\d s$")),
        findsWidgets,
        reason: "The first stage should take about a second",
      );
      expect(
        find.text("progress"),
        findsOneWidget,
        reason: "A signal that left its default should be listed",
      );
    });

    testWidgets("dragging the slider scrubs the stage", (tester) async {
      await pumpDeck(tester);

      final slider = find.byKey(const ValueKey("debug_hud_scrub"));
      await tester.tapAt(
        tester.getRect(slider).centerLeft + const Offset(1, 0),
      );
      await tester.pump();

      expect(
        find.text("at 0.00"),
        findsOneWidget,
        reason: "Tapping the start of the slider should rewind the stage",
      );
      await tester.pump(1.seconds);
      await tester.pump();
      expect(
        find.text("at 1.00"),
        findsOneWidget,
        reason: "After scrubbing the stage should play on to its end",
      );
    });
  });
}
