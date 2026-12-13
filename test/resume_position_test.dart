import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide with three stages that writes its stage into [stage].
class _StagedSlide extends Slide {
  _StagedSlide(this.name)
    : stage = Signal.constant(-1, debugLabel: name),
      id = name;

  @override
  final String id;

  final String name;
  final Signal<int> stage;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (var i = 0; i < 3; i++) {
      yield* ref.stage("stage_${i + 1}", (ref) sync* {
        ref.set(stage, i);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("$name ${ref.watch(stage)}"),
  );
}

class _OtherSlide extends Slide {
  _OtherSlide({this.id = "_OtherSlide"});

  @override
  final String id;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => const Text("other");
}

class _MemoryForTests extends PositionMemory {
  _MemoryForTests([this.position]);

  PresentationPosition? position;

  @override
  PresentationPosition? read() => position;

  @override
  void write(PresentationPosition position) => this.position = position;
}

Presentor _presentor(List<Slide> slides, PresentationPosition start) =>
    Presentor(signals: Signals(), slides: slides, start: start);

extension on WidgetTester {
  Future<void> pressKey(LogicalKeyboardKey key) async {
    await sendKeyEvent(key);
    await pump(16.ms);
  }
}

void main() {
  group("PresentationPosition.tryParse", () {
    test("reads a slide with an optional stage", () {
      expect(
        PresentationPosition.tryParse("7"),
        equals(const PresentationPosition(7)),
        reason: "A bare number should be a slide at stage 0",
      );
      expect(
        PresentationPosition.tryParse(" 7:2 "),
        equals(const PresentationPosition(7, 2)),
        reason: "slide:stage should give both numbers",
      );
    });

    test("rejects anything else", () {
      for (final text in ["", "a", "1:2:3", "-1", "1:-2", "1:"]) {
        expect(
          PresentationPosition.tryParse(text),
          isNull,
          reason: "'$text' is not a valid position",
        );
      }
    });
  });

  group("Presentor start position", () {
    test("starts on the given slide and stage", () {
      final first = _StagedSlide("first");
      final second = _StagedSlide("second");
      final presentor = _presentor([
        first,
        second,
      ], const PresentationPosition(1, 2));

      expect(
        presentor.currentSlideIndex,
        equals(1),
        reason: "The presentor should start on the requested slide",
      );
      expect(
        presentor.signals.read(second.stage),
        equals(2),
        reason: "The slide should be played up to the requested stage",
      );
      expect(
        presentor.position.value,
        equals(const PresentationPosition(1, 2)),
        reason: "The position should report where the presentor started",
      );
    });

    test("clamps a slide or stage past the end", () {
      final slide = _StagedSlide("only");
      final presentor = _presentor([slide], const PresentationPosition(5, 9));

      expect(
        presentor.position.value,
        equals(const PresentationPosition(0, 2)),
        reason: "Positions past the end should land on the last stage",
      );
      expect(
        presentor.signals.read(slide.stage),
        equals(2),
        reason: "The last stage of the slide should be shown",
      );
    });

    test("going back after a jump rewinds and enters earlier slides", () {
      final first = _StagedSlide("first");
      final second = _StagedSlide("second");
      final presentor = _presentor([
        first,
        second,
      ], const PresentationPosition(1, 1))..previousStage();

      expect(
        presentor.signals.read(second.stage),
        equals(0),
        reason: "Going back a stage should replay the jumped to slide",
      );

      presentor.previousStage();
      expect(
        presentor.position.value,
        equals(const PresentationPosition(0, 2)),
        reason: "The earlier slide should be shown at its last stage",
      );
      expect(
        presentor.signals.read(first.stage),
        equals(2),
        reason: "The earlier slide should be played to its last stage",
      );

      presentor.previousStage();
      expect(
        presentor.signals.read(first.stage),
        equals(1),
        reason: "Rewinding within the earlier slide should keep working",
      );
    });

    test("reports every navigation step", () {
      final presentor = _presentor([
        _StagedSlide("first"),
        _StagedSlide("second"),
      ], PresentationPosition.start);
      final seen = <PresentationPosition>[];
      presentor.position.addListener(() => seen.add(presentor.position.value));

      presentor
        ..tick(Duration.zero)
        ..nextStage()
        ..nextStage()
        ..nextStage()
        ..previousStage();

      expect(
        seen,
        equals(const [
          PresentationPosition(0, 1),
          PresentationPosition(0, 2),
          PresentationPosition(1),
          PresentationPosition(0, 2),
        ]),
        reason: "Every stage and slide change should update the position",
      );
    });
  });

  group("PresentationPosition.afterSlidesChanged", () {
    final a = _StagedSlide("a");
    final b = _OtherSlide();

    test("follows the slide when slides are inserted before it", () {
      const position = PresentationPosition(0, 2);
      expect(
        position.afterSlidesChanged(
          [a, b],
          [_OtherSlide(id: "new"), _StagedSlide("a"), b],
        ),
        equals(const PresentationPosition(1, 2)),
        reason: "The slide with the same id should be found at its new index",
      );
    });

    test("picks the matching slide closest to the old index", () {
      const position = PresentationPosition(2, 1);
      expect(
        position.afterSlidesChanged([b, b, a, b], [a, b, b, a, b]),
        equals(const PresentationPosition(3, 1)),
        reason: "With several matches the closest one should win",
      );
    });

    test("follows a slide under another id, not another of its class", () {
      final first = b.withId("first");
      final second = b.withId("second");
      expect(
        const PresentationPosition(
          1,
          1,
        ).afterSlidesChanged([first, second], [second, first]),
        equals(const PresentationPosition(0, 1)),
        reason: "Slides played under other ids are told apart by their ids",
      );
    });

    test("falls back to the same index when the slide is gone", () {
      expect(
        const PresentationPosition(1, 2).afterSlidesChanged([b, a], [b]),
        equals(PresentationPosition.start),
        reason: "A removed slide should fall back to a clamped first stage",
      );
    });
  });

  group("Presentation", () {
    Widget deck(
      List<Slide> slides, {
      PositionMemory positionMemory = PositionMemory.none,
      int? initialSlide,
      int initialStage = 0,
    }) => MaterialApp(
      home: Presentation(
        slides: slides,
        positionMemory: positionMemory,
        initialSlide: initialSlide,
        initialStage: initialStage,
      ),
    );

    testWidgets("starts at initialSlide and initialStage", (tester) async {
      await tester.pumpWidget(
        deck(
          [_StagedSlide("first"), _StagedSlide("second")],
          initialSlide: 1,
          initialStage: 1,
        ),
      );
      await tester.pump();

      expect(
        find.text("second 1"),
        findsOneWidget,
        reason: "The deck should open on the requested slide and stage",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        find.text("second 0"),
        findsOneWidget,
        reason: "Going back should rewind the slide it started on",
      );
    });

    testWidgets("remembers the position and resumes there", (tester) async {
      final memory = _MemoryForTests();
      final slides = [_StagedSlide("first"), _StagedSlide("second")];
      await tester.pumpWidget(deck(slides, positionMemory: memory));
      await tester.pump();

      for (var i = 0; i < 4; i++) {
        await tester.pressKey(LogicalKeyboardKey.arrowRight);
      }
      expect(
        memory.position,
        equals(const PresentationPosition(1, 1)),
        reason: "Every step should be written to the memory",
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        deck([
          _StagedSlide("first"),
          _StagedSlide("second"),
        ], positionMemory: memory),
      );
      await tester.pump();
      expect(
        find.text("second 1"),
        findsOneWidget,
        reason: "A restarted deck should resume at the remembered position",
      );
    });

    testWidgets("initialSlide wins over the remembered position", (
      tester,
    ) async {
      await tester.pumpWidget(
        deck(
          [_StagedSlide("first"), _StagedSlide("second")],
          positionMemory: _MemoryForTests(const PresentationPosition(1, 2)),
          initialSlide: 0,
          initialStage: 1,
        ),
      );
      await tester.pump();

      expect(
        find.text("first 1"),
        findsOneWidget,
        reason: "An explicit start in code should beat the remembered one",
      );
    });

    testWidgets("hot reload keeps the slide when the list changes", (
      tester,
    ) async {
      final edited = _StagedSlide("edited");
      await tester.pumpWidget(deck([_OtherSlide(), edited]));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pressKey(LogicalKeyboardKey.arrowRight);
      }
      expect(
        find.text("edited 2"),
        findsOneWidget,
        reason: "Setup: the deck should be on the last stage of the slide",
      );

      final reloaded = _StagedSlide("edited");
      tester.binding.reassembleApplication().ignore();
      await tester.pumpWidget(
        deck([_OtherSlide(id: "inserted"), _OtherSlide(), reloaded]),
      );
      await tester.pump();

      expect(
        find.text("edited 2"),
        findsOneWidget,
        reason: "After a hot reload the new slide should show the same stage",
      );

      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(
        find.text("edited 1"),
        findsOneWidget,
        reason: "Going back after a hot reload should rewind normally",
      );
    });

    testWidgets("a normal rebuild keeps the running presentation", (
      tester,
    ) async {
      final slide = _StagedSlide("slide");
      await tester.pumpWidget(deck([slide]));
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.arrowRight);

      await tester.pumpWidget(deck([slide, _OtherSlide()]));
      await tester.pump();

      expect(
        find.text("slide 1"),
        findsOneWidget,
        reason: "Rebuilding without a hot reload should not restart anything",
      );
    });
  });
}
