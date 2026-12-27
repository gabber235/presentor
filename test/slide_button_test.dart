import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _Page extends Slide {
  const _Page(this.button);

  final Widget button;

  @override
  String get id => "button";

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.centerRight, child: button);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("before", (ref) sync* {});
    yield ref.stage("after", (ref) sync* {});
  }
}

void main() {
  setUp(Playthrough.forgetShared);
  const border = CircleBorder(
    side: BorderSide(color: Color(0xff754322), width: 3),
  );
  var presses = 0;
  final button = find.byType(SlideButton);
  Future<Presentor> open(
    WidgetTester tester, {
    bool enabled = true,
    Widget? child,
  }) async {
    presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Presentation(
          positionMemory: PositionMemory.none,
          designSize: null,
          slides: [
            _Page(
              SlideButton(
                label: "Play",
                onTap: enabled ? () => presses++ : null,
                focusBorder: border,
                child: child ?? const Text("▶"),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(1.seconds);
    return tester
        .widget<PresentationData>(find.byType(PresentationData).first)
        .presentor;
  }

  testWidgets("Small artwork gets a finger sized target even at the edge", (
    tester,
  ) async {
    final show = await open(
      tester,
      child: const SizedBox.square(dimension: 10),
    );
    final area = tester.getRect(button);
    expect(
      area.shortestSide,
      greaterThanOrEqualTo(48),
      reason:
          "The hit area must be at least 48 logical pixels in both directions",
    );
    await tester.tapAt(area.topLeft + const Offset(2, 2));
    await tester.pump();
    expect(
      presses,
      1,
      reason: "The padded area should activate the button once",
    );
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "A tap on the button must beat the slide edge gesture",
    );
  });

  for (final key in [
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
  ]) {
    testWidgets(
      "${key.debugName} activates the focused drawing and leaves clicker keys alone",
      (tester) async {
        final show = await open(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(
          presses,
          1,
          reason: "A single key press must trigger one action",
        );
        expect(
          show.position.value,
          PresentationPosition.start,
          reason: "The slide should keep its position",
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
        await tester.pump();
        expect(
          show.position.value.stage,
          1,
          reason: "Page Down still advances while a drawing has focus",
        );
      },
    );
  }

  testWidgets("Keyboard focus shows the chosen outline", (tester) async {
    await open(tester);
    final ring = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.decoration is ShapeDecoration &&
          (w.decoration as ShapeDecoration).shape == border,
    );
    expect(ring, findsNothing, reason: "A resting drawing must stay unchanged");
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      ring,
      findsOneWidget,
      reason: "Tab should reveal the outline that fits this drawing",
    );
  });

  testWidgets("A screen reader gets a single named button with an action", (
    tester,
  ) async {
    await open(tester);
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: "Play",
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
      ),
      reason: "Only the intended label should be announced",
    );
  });

  testWidgets("A disabled drawing cannot be activated or take focus", (
    tester,
  ) async {
    final show = await open(tester, enabled: false);
    await tester.tap(button);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      tester.getSemantics(button),
      matchesSemantics(label: "Play", isButton: true, hasEnabledState: true),
      reason: "The inactive control must expose no action",
    );
    expect(
      show.position.value,
      PresentationPosition.start,
      reason: "A disabled control must not become an edge tap",
    );
  });
}
