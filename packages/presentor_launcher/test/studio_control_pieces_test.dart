import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "knob_studio.dart";

/// A slide that shows nothing, for controls that are only changed.
class _Blank extends Slide {
  const _Blank(this.controls);

  @override
  final List<StudioControl> controls;

  @override
  String get id => "Blank";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) => [wait(1.seconds)]);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  Future<void> open(WidgetTester tester, List<StudioControl> controls) =>
      tester.openControls(folder, [_Blank(controls)]);

  testWidgets("a long list is searched, also by the knobs in a panel", (
    tester,
  ) async {
    final hidden = Knob.number("glow", 1);
    final panel = StudioPanel(
      title: "Lamp",
      knobs: [hidden],
      builder: (context, edit) => const SizedBox(height: 20),
    );
    await open(tester, [
      for (var index = 0; index < 9; index++)
        Knob.toggle("row$index", fallback: false),
      panel,
    ]);
    Iterable<String> found() => tester
        .widgetList(find.byWidgetPredicate((widget) => widget is KnobControl))
        .map((control) => (control as KnobControl).edit.label);
    final search = find.byKey(const ValueKey("settings_search"));
    await tester.enterText(search, "row3");
    await tester.pumpAndSettle();
    expect(found(), ["Row3"], reason: "only what is asked for should show");
    await tester.enterText(search, "GLOW");
    await tester.pumpAndSettle();
    expect(found(), ["Lamp"], reason: "a panel is found by what it changes");
    await tester.enterText(search, "nothing like it");
    await tester.pumpAndSettle();
    expect(
      find.text("No matching settings"),
      findsOneWidget,
      reason: "an empty list should say why",
    );
  });

  testWidgets("two knobs with one name are told apart from the start", (
    tester,
  ) async {
    await open(tester, [Knob.number("size", 1), Knob.number("size", 2)]);
    expect(
      find.textContaining('Settings named "size" change together.'),
      findsOneWidget,
      reason: "the author should read that they change together",
    );
  });

  testWidgets("rows are moved by their grip", (tester) async {
    final player = Knob.text("player", "");
    final scores = Knob.rows(
      "scores",
      [player],
      [
        for (final name in ["Blue", "Red", "Green"]) KnobValues({player: name}),
      ],
    );
    await open(tester, [scores]);
    final grips = inLine("Scores", find.byIcon(Icons.drag_indicator_rounded));
    final gesture = await tester.startGesture(tester.getCenter(grips.first));
    for (var step = 0; step < 10; step++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(16.ms);
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(folder.saved("scores"), [
      {"player": "Red"},
      {"player": "Green"},
      {"player": "Blue"},
    ], reason: "the first row should have moved below the others");
  });

  testWidgets("a box is moved by its middle and resized by a corner", (
    tester,
  ) async {
    final card = Knob.box("card", const Rect.fromLTWH(100, 50, 80, 40));
    await open(tester, [card]);
    final scale = tester.slideScale;
    final grips = gripOf("Card");
    Offset middleOf(int index) => tester.getCenter(
      find.descendant(of: grips.at(index), matching: find.byType(CustomPaint)),
    );
    await tester.dragFrom(middleOf(0), const Offset(20, 10) * scale);
    await tester.pumpAndSettle();
    expect(folder.saved("card"), {
      "x": 120.0,
      "y": 60.0,
      "width": 80.0,
      "height": 40.0,
    }, reason: "the middle should move all of it");
    await tester.dragFrom(middleOf(4), const Offset(10, 20) * scale);
    await tester.pumpAndSettle();
    expect(folder.saved("card"), {
      "x": 120.0,
      "y": 60.0,
      "width": 90.0,
      "height": 60.0,
    }, reason: "the lower right corner should leave the others alone");
    await tester.dragFrom(middleOf(4), const Offset(-150, -100) * scale);
    await tester.pumpAndSettle();
    expect(folder.saved("card"), {
      "x": 120.0,
      "y": 60.0,
      "width": 1.0,
      "height": 1.0,
    }, reason: "a box should never turn inside out");
  });

  testWidgets("a colour is picked with the pointer, a drag as one step", (
    tester,
  ) async {
    final accent = Knob.color("accent", const Color(0xFF3A5BFF));
    final studio = await tester.openControls(folder, [
      _Blank([accent]),
    ]);
    await tester.tap(find.bySemanticsLabel("Pick a color"));
    await tester.pumpAndSettle();
    final shade = tester.getRect(find.bySemanticsLabel("Shade"));
    final gesture = await tester.startGesture(shade.center);
    await gesture.moveTo(shade.centerRight - const Offset(1, 0));
    await tester.pump(16.ms);
    await gesture.moveTo(shade.topRight + const Offset(100, -100));
    await tester.pump(16.ms);
    await gesture.up();
    await tester.pumpAndSettle();
    final picked = HSVColor.fromColor(accent.valueIn(folder.read().settings));
    expect(
      [picked.saturation, picked.value],
      [1, 1],
      reason: "past the corner is the fullest shade",
    );
    expect(
      picked.hue,
      closeTo(HSVColor.fromColor(accent.fallback).hue, 1),
      reason: "the hue should stay",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(folder.saved("accent"), isNull, reason: "it was one drag");
  });

  testWidgets("the letter of a field is dragged to change its number", (
    tester,
  ) async {
    final place = Knob.position("place", const Offset(100, 60));
    final studio = await tester.openControls(folder, [
      _Blank([place]),
    ]);
    final letter = inLine("Place", find.text("X"));
    final gesture = await tester.startGesture(tester.getCenter(letter));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump(16.ms);
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump(16.ms);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(folder.saved("place"), {
      "x": 125.0,
      "y": 60.0,
    }, reason: "two pixels are one step");
    await studio.undo();
    await tester.pumpAndSettle();
    expect(folder.saved("place"), isNull, reason: "it was one drag");
  });

  testWidgets("a screen reader hears the name of every control once", (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final place = Knob.position("place", const Offset(100, 60));
    final speed = Knob.number("speed", 2, min: 0, max: 4);
    final shows = Knob.toggle("shows", fallback: true);
    await open(tester, [place, speed, shows]);
    final heardLabels = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.getSemanticsData().label,
    ];
    int heard(String label) =>
        heardLabels.where((heard) => heard == label).length;
    expect(
      [heard("Place, X"), heard("Place, Y"), heard("Shows")],
      [1, 1, 1],
      reason: "each should say what it is a part of",
    );
    expect(
      heard("Speed"),
      2,
      reason: "the slider and the field are two controls of one value",
    );
    handle.dispose();
  });

  testWidgets("a place in a space from 0 to 1 is dragged in its step", (
    tester,
  ) async {
    final focus = Knob.position("focus", const Offset(.5, .5), step: .01);
    await tester.openControls(folder, [_Unit(focus)]);
    await tester.pump();
    final scale = tester.slideScale;
    final dot = find.descendant(
      of: gripOf("Focus"),
      matching: find.byType(CustomPaint),
    );
    await tester.drag(dot, Offset(32, 18) * scale);
    await tester.pumpAndSettle();
    expect(folder.saved("focus"), {
      "x": .6,
      "y": .6,
    }, reason: "a tenth of the slide is a tenth of the space");
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(folder.saved("focus"), {
      "x": .61,
      "y": .6,
    }, reason: "an arrow key goes one step");
  });
}

/// A slide whose space goes from 0 to 1 over the whole of it.
class _Unit extends _Blank {
  _Unit(this.focus) : super([focus]);

  final Knob<Offset> focus;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.fill,
    child: KnobSpace(
      knobs: [focus],
      child: const SizedBox.square(dimension: 1),
    ),
  );
}
