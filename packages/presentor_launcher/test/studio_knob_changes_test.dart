import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

import "knob_studio.dart";

final _pause = Knob.duration("pause", 3.seconds, max: 6.seconds);
final _count = Knob.integer("count", 5, min: 0, max: 100);
final _speed = Knob.number("speed", 10);
final _left = Knob.number("left", 100);
final _top = Knob.number("top", 60);
final _side = Knob.choice("side", "a", {"a": "Left", "b": "Right"});

/// A value of the talk that says nothing about when two are the same.
class _Lamp {
  const _Lamp(this.at);

  final Offset at;
}

class _LampKind extends KnobKind<_Lamp> {
  const _LampKind();

  @override
  _Lamp load(Object saved) => switch (saved) {
    [final num x, final num y] => _Lamp(Offset(x.toDouble(), y.toDouble())),
    _ => throw const FormatException("A lamp has a place"),
  };

  @override
  Object save(_Lamp value) => [value.at.dx, value.at.dy];

  @override
  Widget control(BuildContext context, KnobEdit<_Lamp> edit) =>
      const SizedBox(height: 20);

  @override
  Widget handle(BuildContext context, KnobEdit<_Lamp> edit) =>
      KnobGrip(edit, at: (lamp) => lamp.at, move: (_, to) => _Lamp(to));
}

final _lamp = Knob(
  "lamp",
  const _Lamp(Offset(100, 60)),
  kind: const _LampKind(),
);

/// A slide that waits as long as [_pause] says and shows the other knobs.
class _Page extends Slide {
  const _Page(this.id, [this.controls = const []]);

  @override
  final String id;

  @override
  final List<StudioControl> controls;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Text("$id ${ref.watch(_count)} ${ref.watch(_side)}"),
        Positioned(
          key: const ValueKey("lamp"),
          left: ref.watch(_lamp).at.dx,
          top: ref.watch(_lamp).at.dy,
          child: const SizedBox.square(dimension: 10),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) => [wait(ref.read(_pause))]);
  }
}

/// Two halves of a slide, each the space of knobs of its own.
class _Halves extends Slide {
  const _Halves(this.left, this.right, {required this.controls});

  final List<Knob<Object>> left;
  final List<Knob<Object>> right;

  @override
  final List<StudioControl> controls;

  @override
  String get id => "Halves";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) => [wait(1.seconds)]);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final knobs in [left, right])
        Expanded(
          child: KnobSpace(knobs: knobs, child: const SizedBox.expand()),
        ),
    ],
  );
}

Finder _dot(String label) =>
    find.descendant(of: gripOf(label), matching: find.byType(CustomPaint));

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  Future<void> frames(WidgetTester tester, int count) async {
    for (var frame = 0; frame < count; frame++) {
      await tester.pump(16.ms);
    }
  }

  /// Whether nothing of a change is left, so the next one is a new one.
  Future<void> expectFree(WidgetTester tester, StudioController studio) async {
    await tester.pumpAndSettle();
    expect(
      (studio.previewing, studio.cancelGesture == null),
      (false, true),
      reason: "a change that ended should leave the studio free",
    );
    await studio.flush();
    studio.editOf(_count).set(KnobValues({_count: 8}));
    await tester.pumpAndSettle();
    expect(folder.saved("count"), 8, reason: "the next change should be saved");
  }

  group("a change of how long the slide itself takes", () {
    Future<(StudioController, TestGesture)> hold(WidgetTester tester) async {
      final studio = await tester.openControls(folder, [
        _Page("One", [_pause, _count]),
        const _Page("Two"),
      ]);
      studio.goToSlide(0);
      await tester.pumpAndSettle();
      final slider = find.descendant(
        of: inLine("Pause", find.byType(KnobSlider)),
        matching: find.byType(Slider),
      );
      final gesture = await tester.startGesture(tester.getCenter(slider));
      for (var step = 0; step < 6; step++) {
        await gesture.moveBy(const Offset(-8, 0));
        await tester.pump(16.ms);
      }
      await frames(tester, 30);
      return (studio, gesture);
    }

    testWidgets("stays on the slide and is saved", (tester) async {
      final (studio, gesture) = await hold(tester);
      expect(studio.shownSlide, 0, reason: "the slide should stay");
      expect(
        inLine("Pause", find.byType(KnobSlider)),
        findsOneWidget,
        reason: "the slider in hand should stay",
      );
      await gesture.up();
      await frames(tester, 30);
      expect(
        studio.shownSlide,
        0,
        reason: "the presenter should still see the slide they changed",
      );
      final saved = _pause.valueIn(folder.read().settings);
      expect(
        saved,
        lessThan(3.seconds),
        reason: "the shorter time should be saved",
      );
      await expectFree(tester, studio);
    });

    testWidgets("is given up with Escape, and the next is not", (tester) async {
      final (studio, gesture) = await hold(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester, 3);
      await gesture.moveBy(const Offset(-8, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        folder.saved("pause"),
        isNull,
        reason: "Escape should leave the time as it was",
      );
      await expectFree(tester, studio);
    });
  });

  for (final (name, start) in <(String, Future<void> Function(WidgetTester))>[
    (
      "a slider",
      (tester) async {
        final slider = tester.getCenter(
          inLine("Count", find.byType(KnobSlider)),
        );
        final gesture = await tester.startGesture(slider);
        await gesture.moveBy(const Offset(30, 0));
      },
    ),
    (
      "a handle",
      (tester) async {
        final gesture = await tester.startGesture(
          tester.getCenter(_dot("Lamp")),
        );
        await gesture.moveBy(const Offset(30, 0));
      },
    ),
    (
      "an arrow key",
      (tester) async {
        await tester.tap(inLine("Count", find.byType(KnobSlider)));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      },
    ),
  ]) {
    testWidgets("$name that goes away in a change ends it", (tester) async {
      final studio = await tester.openControls(folder, [
        _Page("One", [_count, _lamp]),
        const _Page("Two"),
      ]);
      await start(tester);
      await tester.pump(16.ms);
      studio.goToSlide(1);
      await tester.pumpAndSettle();
      expect(
        studio.shownSlide,
        1,
        reason: "the presenter asked for the other slide",
      );
      await expectFree(tester, studio);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    });
  }

  testWidgets("a text that does not read is not saved when its field goes", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, [
      _Page("One", [_count]),
      const _Page("Two"),
    ]);
    await tester.enterText(inLine("Count", find.byType(TextField)), "12");
    await tester.pump();
    await tester.enterText(inLine("Count", find.byType(TextField)), "12x");
    await tester.pump();
    studio.goToSlide(1);
    await tester.pumpAndSettle();
    expect(
      folder.saved("count"),
      isNull,
      reason: "the field said that 12x is no number",
    );
    await expectFree(tester, studio);
  });

  testWidgets("a value without an equality of its own is followed all along", (
    tester,
  ) async {
    await tester.openControls(folder, [
      _Page("One", [_lamp]),
    ]);
    final scale = tester.slideScale;
    final before = tester.getTopLeft(find.byKey(const ValueKey("lamp")));
    final gesture = await tester.startGesture(tester.getCenter(_dot("Lamp")));
    for (var step = 1; step <= 4; step++) {
      await gesture.moveBy(Offset(10 * scale, 0));
      await tester.pump(16.ms);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey("lamp"))) - before,
        within(distance: scale, from: Offset(10.0 * step, 0) * scale),
        reason: "move $step should show on the slide",
      );
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(folder.saved("lamp"), [140.0, 60.0], reason: "and be saved");
  });

  testWidgets("a handle writes only what it changed", (tester) async {
    final panel = StudioPanel(
      title: "Card",
      knobs: [_left, _top, _side],
      builder: (context, card) => const SizedBox(height: 20),
      handle: (context, card) => KnobGrip(
        card,
        at: (values) => Offset(values.read(_left), values.read(_top)),
        move: (values, to) => values.having(_left, to.dx).having(_top, to.dy),
      ),
    );
    await tester.openControls(folder, [
      _Page("One", [panel]),
    ]);
    final gesture = await tester.startGesture(tester.getCenter(_dot("Card")));
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump(16.ms);
    folder
      ..save("side", "b")
      ..follow();
    await frames(tester, 3);
    expect(
      find.text("One 5 b"),
      findsOneWidget,
      reason: "what another process wrote should show while dragging",
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump(16.ms);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      [folder.saved("side"), folder.saved("top"), folder.saved("left")],
      ["b", isNull, greaterThan(100)],
      reason: "only the side that was dragged is this change",
    );
  });

  testWidgets("the handles of one panel lie where their values show", (
    tester,
  ) async {
    final near = Knob.position("near", const Offset(10, 10));
    final far = Knob.position("far", const Offset(10, 10));
    final panel = StudioPanel(
      title: "Card",
      knobs: [near, far],
      builder: (context, card) => const SizedBox(height: 20),
    );
    await tester.openControls(folder, [
      _Halves([near], [far], controls: [panel]),
    ]);
    await tester.pump();
    final between =
        tester.getCenter(_dot("Card, Far")) -
        tester.getCenter(_dot("Card, Near"));
    expect(
      between.dx,
      closeTo(160 * tester.slideScale, 1),
      reason: "each place is measured in the half of the slide that names it",
    );
  });

  testWidgets("a panel says which knob it forgot to name", (tester) async {
    final panel = StudioPanel(
      title: "Forgetful",
      knobs: [_left],
      builder: (context, card) => Text("${card.of(_top).value}"),
    );
    await tester.openControls(folder, [
      _Page("One", [panel]),
    ]);
    while (tester.takeException() != null) {}
    expect(
      find.descendant(
        of: find.byKey(const ValueKey("studio_settings")),
        matching: find.textContaining("top"),
      ),
      findsOneWidget,
      reason: "the author should read which knob to add",
    );
  });

  testWidgets("a number without limits is dragged in even steps", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, [
      _Page("One", [_speed]),
    ]);
    final lead = find.descendant(
      of: lineOf("Speed"),
      matching: find.text("\u21c4"),
    );
    final gesture = await tester.startGesture(tester.getCenter(lead));
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump(16.ms);
    final seen = <double>[];
    for (var step = 0; step < 12; step++) {
      await gesture.moveBy(const Offset(-2, 0));
      await tester.pump(16.ms);
      seen.add(studio.editOf(_speed).of(_speed).value);
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final steps = [
      for (var i = 1; i < seen.length; i++)
        ((seen[i - 1] - seen[i]) * 1000).round(),
    ];
    expect(
      steps.toSet(),
      hasLength(1),
      reason: "every two pixels should be the same step: $seen",
    );
  });

  testWidgets("a bare number in a time field is in the unit it shows", (
    tester,
  ) async {
    final wait = Knob.duration("wait", 800.ms);
    await tester.openControls(folder, [
      _Page("One", [wait]),
    ]);
    final field = inLine("Wait", find.byType(TextField));
    Future<Duration> typed(List<String> texts) async {
      await tester.tap(field);
      for (final text in texts) {
        await tester.enterText(field, text);
        await tester.pump();
      }
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      return wait.valueIn(folder.read().settings);
    }

    expect(
      await typed(["9", "90", "900"]),
      900.ms,
      reason: "800 ms becomes 900 ms",
    );
    expect(
      await typed(["1", "12", "120", "1200", "12000"]),
      12.seconds,
      reason: "the unit should stay while the number is typed",
    );
    expect(await typed(["2"]), 2.seconds, reason: "12 s becomes 2 s");
  });

  testWidgets("a bad field of one row leaves the other rows alone", (
    tester,
  ) async {
    final player = Knob.text("player", "");
    final points = Knob.integer("points", 0, min: 0);
    final scores = Knob.rows("scores", [player, points], const []);
    folder.save("scores", [
      {"player": "Red", "points": 3},
      {"player": "Blue", "points": -4},
    ]);
    await tester.openControls(folder, [
      _Page("One", [scores]),
    ]);
    expect(
      find.textContaining("row 2"),
      findsOneWidget,
      reason: "the presenter should read which row is wrong",
    );
    await tester.tap(find.text("Add a row"));
    await tester.pumpAndSettle();
    expect(folder.saved("scores"), [
      {"player": "Red", "points": 3},
      {"player": "Blue", "points": -4},
      {"player": "", "points": 0},
    ], reason: "a click elsewhere should lose nothing of what was saved");
  });

  testWidgets("a control listed twice shows once", (tester) async {
    await tester.openControls(folder, [
      _Page("One", [_count, _side, _count]),
    ]);
    for (final label in ["Count", "Side"]) {
      expect(lineOf(label), findsOneWidget, reason: "one knob is one setting");
    }
  });

  testWidgets("a refused value is told in a panel the talk draws", (
    tester,
  ) async {
    folder.save("side", "gone");
    final panel = StudioPanel(
      title: "Card",
      knobs: [_side],
      builder: (context, card) => const SizedBox(height: 20),
    );
    await tester.openControls(folder, [
      _Page("One", [panel]),
    ]);
    expect(
      find.textContaining("gone"),
      findsOneWidget,
      reason: "the presenter should read why their choice does not show",
    );
  });

  testWidgets("taking a handle beside an open waveform moves nothing", (
    tester,
  ) async {
    folder.sounds();
    final studio = await tester.openControls(folder, [
      _Page("One", [_lamp]),
      _Page("Two", [_lamp]),
    ]);
    studio
      ..seek(3500.ms, sound: false)
      ..selectPlacement(studio.timeline.clips.single)
      ..openWaveform();
    await tester.pumpAndSettle();
    final slide = studio.shownSlide;
    final head = studio.playhead;
    expect(slide, 0, reason: "the clip plays on the first slide");
    final gesture = await tester.startGesture(tester.getCenter(_dot("Lamp")));
    await gesture.moveBy(const Offset(20, 0));
    await frames(tester, 3);
    expect(
      (studio.shownSlide, studio.playhead),
      (slide, head),
      reason: "the slide under the pointer should stay",
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(studio.playhead, head, reason: "also once it is let go");
  });

  testWidgets("a colour is picked with the keys alone", (tester) async {
    final accent = Knob.color(
      "accent",
      const Color(0xFF3A5BFF),
      swatches: const [Color(0xFF112233)],
    );
    await tester.openControls(folder, [
      _Page("One", [accent]),
    ]);
    Future<void> tabTo(String label) async {
      for (var tab = 0; tab < 40; tab++) {
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null) {
          final semantics = focused
              .findAncestorWidgetOfExactType<Semantics>()
              ?.properties
              .label;
          if (semantics == label) return;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      fail("Tab should reach $label");
    }

    await tabTo("#112233");
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(folder.saved("accent"), "#112233", reason: "Enter takes a swatch");
    await tabTo("Pick a colour");
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tabTo("Hue");
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      folder.saved("accent"),
      isNot("#112233"),
      reason: "the arrow keys change the hue",
    );
  });

  test("steps of a quarter and of two and a half are kept", () {
    const quarter = NumberKind(min: 0, max: 2, step: .25);
    const wide = NumberKind(min: 0, max: 10, step: 2.5);
    expect(
      [quarter.show(.25), quarter.show(.75), wide.show(2.5), wide.show(7.5)],
      ["0.25", "0.75", "2.5", "7.5"],
      reason: "a step should read as it is",
    );
  });

  for (final (step, max, wanted) in [(.25, 2.0, .25), (2.5, 10.0, 2.5)]) {
    testWidgets("an arrow key goes one step of $step", (tester) async {
      final knob = Knob.number("size", 0, min: 0, max: max, step: step);
      await tester.openControls(folder, [
        _Page("One", [knob]),
      ]);
      FocusScope.of(
        tester.element(inLine("Size", find.byType(KnobSlider))),
      ).requestFocus(
        Focus.of(
          tester.element(inLine("Size", find.byType(ExcludeFocus)).first),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(folder.saved("size"), wanted, reason: "from 0 to $step");
    });
  }
}
