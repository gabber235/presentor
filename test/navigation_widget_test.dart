import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _stage = Signal.constant(0, debugLabel: "stage");

class _StagedSlide extends Slide {
  const _StagedSlide();

  @override
  String get id => "_StagedSlide";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      ref.set(_stage, 0);
    });
    yield ref.stage("two", (ref) sync* {
      ref.set(_stage, 1);
    });
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("first ${ref.watch(_stage)}"),
  );
}

class _StaticSlide extends Slide {
  const _StaticSlide(this.label) : id = label;

  @override
  final String id;

  @override
  final String label;

  @override
  Turn turn(AnimationRef ref) =>
      const Turn.slide(duration: Duration(milliseconds: 100));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) =>
      SizedBox.expand(child: Center(child: Text(label)));
}

Future<Presentor> _pumpDeck(WidgetTester tester, List<Slide> slides) async {
  await tester.pumpWidget(MaterialApp(home: Presentation(slides: slides)));
  await tester.pump();
  return tester
      .widget<PresentationData>(find.byType(PresentationData))
      .presentor;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump(16.ms);
  await tester.pump(500.ms);
}

void main() {
  testWidgets("arrow keys move through stages and slides", (tester) async {
    final presentor = await _pumpDeck(tester, const [
      _StagedSlide(),
      _StaticSlide("second"),
    ]);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(
      find.text("first 1"),
      findsOneWidget,
      reason: "The first press should advance a stage within the slide",
    );

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(
      presentor.currentSlideIndex,
      equals(1),
      reason: "The second press should finish the slide and show the next one",
    );

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(
      presentor.currentSlideIndex,
      equals(0),
      reason: "Going back from the first stage of slide 2 should enter slide 1",
    );
    expect(
      find.text("first 1"),
      findsOneWidget,
      reason: "Slide 1 should be shown at its last stage",
    );

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(
      find.text("first 0"),
      findsOneWidget,
      reason: "Another back press should rewind slide 1 by one stage",
    );
  });

  testWidgets("a slide without a script waits for the presenter", (
    tester,
  ) async {
    final presentor = await _pumpDeck(tester, const [
      _StaticSlide("one"),
      _StaticSlide("two"),
    ]);
    await tester.pump(1.seconds);

    expect(
      presentor.currentSlideIndex,
      equals(0),
      reason: "A slide without a script must not be skipped",
    );

    await _press(tester, LogicalKeyboardKey.space);
    expect(
      presentor.currentSlideIndex,
      equals(1),
      reason: "Space should move to the next slide",
    );

    await _press(tester, LogicalKeyboardKey.pageUp);
    await tester.pump(1.seconds);
    expect(
      presentor.currentSlideIndex,
      equals(0),
      reason: "Going back into a finished slide must not bounce forward again",
    );
  });

  testWidgets("pressing next at the end does not run past the deck", (
    tester,
  ) async {
    final presentor = await _pumpDeck(tester, const [
      _StaticSlide("one"),
      _StaticSlide("two"),
    ]);

    for (var press = 0; press < 5; press++) {
      await _press(tester, LogicalKeyboardKey.arrowRight);
    }
    await _press(tester, LogicalKeyboardKey.arrowLeft);

    expect(
      presentor.currentSlideIndex,
      equals(1),
      reason: "A single back press from the end should show the last slide",
    );
    expect(
      find.text("two"),
      findsOneWidget,
      reason: "The last slide should still be visible",
    );
  });

  testWidgets("swiping navigates like the arrow keys", (tester) async {
    final presentor = await _pumpDeck(tester, const [
      _StaticSlide("one"),
      _StaticSlide("two"),
    ]);

    await tester.fling(find.byType(Swiper), const Offset(-80, -250), 1000);
    await tester.pump(500.ms);
    expect(
      presentor.currentSlideIndex,
      equals(0),
      reason: "A mostly vertical movement should stay on the slide",
    );

    await tester.fling(find.byType(Swiper), const Offset(-300, 0), 1000);
    await tester.pump(500.ms);
    expect(
      presentor.currentSlideIndex,
      equals(1),
      reason: "Swiping left should go to the next slide",
    );

    await tester.fling(find.byType(Swiper), const Offset(300, 0), 1000);
    await tester.pump(500.ms);
    expect(
      presentor.currentSlideIndex,
      equals(0),
      reason: "Swiping right should go back",
    );
  });
}
