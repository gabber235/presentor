import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _stage = Signal.constant(0, debugLabel: "stage");

/// A slide of three stages that shows its id and stage, as `a 2`.
class _Staged extends Slide {
  const _Staged(this.id);

  @override
  final String id;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    for (final (index, name) in ["one", "two", "three"].indexed) {
      yield* ref.stage(name, (ref) sync* {
        ref.set(_stage, index);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Center(child: Text("$id ${ref.watch(_stage)}")),
  );
}

const _slides = [_Staged("a"), _Staged("b"), _Staged("c")];

extension on WidgetTester {
  Future<Presentor> present({int start = 0}) async {
    await pumpWidget(
      MaterialApp(
        home: Presentation(
          slides: _slides,
          positionMemory: PositionMemory.none,
          initialSlide: start,
        ),
      ),
    );
    await pump();
    return widget<PresentationData>(find.byType(PresentationData)).presentor;
  }

  Future<void> pressKey(LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await sendKeyEvent(key);
    if (shift) await sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pump(16.ms);
    await pump(2.seconds);
  }
}

void main() {
  testWidgets("Shift + Right goes to the first stage of the next slide", (
    tester,
  ) async {
    final presentor = await tester.present();
    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    for (final key in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.pageDown,
    ]) {
      final before = presentor.currentSlideIndex;
      await tester.pressKey(key, shift: true);
      expect(
        presentor.position.value,
        equals(PresentationPosition(before + 1)),
        reason: "Shift + $key should skip the stages left on the slide",
      );
    }
    expect(
      find.text("c 0"),
      findsOneWidget,
      reason: "the slide skipped to should show its first stage",
    );

    await tester.pressKey(LogicalKeyboardKey.arrowRight, shift: true);
    expect(
      presentor.position.value,
      equals(const PresentationPosition(2, 2)),
      reason: "on the last slide it should go to that slide's last stage",
    );
  });

  testWidgets("Shift + Left goes to the first stage of the slide before", (
    tester,
  ) async {
    final presentor = await tester.present(start: 2);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);

    for (final key in [
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.pageUp,
    ]) {
      final before = presentor.currentSlideIndex;
      await tester.pressKey(key, shift: true);
      expect(
        presentor.position.value,
        equals(PresentationPosition(before - 1)),
        reason: "Shift + $key should go to the first stage of the slide before",
      );
    }
    expect(
      find.text("a 0"),
      findsOneWidget,
      reason: "the slide gone back to should show its first stage",
    );

    await tester.pressKey(LogicalKeyboardKey.arrowLeft, shift: true);
    expect(
      presentor.position.value,
      equals(PresentationPosition.start),
      reason: "on the first slide it should stay at its first stage",
    );
  });

  testWidgets("plain Right and Left still move one stage", (tester) async {
    final presentor = await tester.present();
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    expect(
      presentor.position.value,
      equals(const PresentationPosition(0, 1)),
      reason: "Right without Shift should go one stage on",
    );
  });
}
