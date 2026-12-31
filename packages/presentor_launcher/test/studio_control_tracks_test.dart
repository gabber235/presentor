import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/clock_reading.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

import "knob_studio.dart";

/// The seconds of a story that goes five times as fast in the first stage.
final _story = Signal.constant(0.0, debugLabel: "story");
final _from = Knob.number("from", 2);
final _until = Knob.number("until", 6);

KnobTrack _rainOf(SignalReader read, KnobEdit<KnobValues> edit) => KnobTrack(
  clock: _story,
  chosen: read(_story) > 5 ? 0 : null,
  looksAt: (_) => 4,
  spans: [
    edit.part(
      (values) => KnobSpan(values.read(_from), values.read(_until)),
      (values, span) =>
          values.having(_from, span.start).having(_until, span.end),
      label: "Shower",
    ),
  ],
);

StudioPanel _rain({
  KnobTrack? Function(SignalReader, KnobEdit<KnobValues>) track = _rainOf,
}) => StudioPanel(
  title: "Rain",
  knobs: [_from, _until],
  builder: (context, edit) => ConsumerBuilder(
    builder: (context, ref) =>
        Text("Second ${ref.watch(_story).toStringAsFixed(1)}"),
  ),
  track: track,
);

class _Story extends Slide {
  const _Story();

  @override
  String get id => "Story";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "fast",
      (ref) => [_story(10, 2.seconds, curve: Curves.linear)],
    );
    yield ref.stage(
      "slow",
      (ref) => [_story(12, 2.seconds, curve: Curves.linear)],
    );
  }
}

extension on WidgetTester {
  Future<StudioController> openRain(
    TalkFolder folder, {
    StudioPanel? rain,
    List<StudioControl> before = const [],
  }) => openControls(
    folder,
    const [_Story()],
    talk: [...before, rain ?? _rain()],
    size: const Size(1800, 1000),
  );

  Rect get shower => getRect(
    find.ancestor(of: find.text("Shower"), matching: find.byType(Container)),
  );

  /// How wide a second of the talk is on the timeline.
  double get second => shower.width / .8;

  Future<void> dragAt(Offset at, double by) async {
    await dragFrom(at, Offset(by, 0));
    await pumpAndSettle();
  }
}

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  testWidgets("a block lies where the talk is while its clock is in it", (
    tester,
  ) async {
    final studio = await tester.openRain(folder);
    final block = tester.shower;
    await tester.tapAt(block.center);
    await tester.pumpAndSettle();
    expect(
      studio.playhead.inMilliseconds,
      closeTo(800, 10),
      reason: "Second 4 of the story is .8 seconds into the talk",
    );
    expect(
      find.text("Second 4.0"),
      findsOneWidget,
      reason: "A panel should follow what the slide shows",
    );
    expect(
      folder.saved("from"),
      isNull,
      reason: "A click should change nothing",
    );
  });

  testWidgets("a drag moves it and is one step to undo", (tester) async {
    await tester.openRain(folder);
    final block = tester.shower;
    final by = tester.second * .4;
    await tester.dragAt(block.center, by);
    expect(
      folder.saved("from"),
      closeTo(4, .2),
      reason: "A drag over .4 seconds of the talk is 2 of the story there",
    );
    expect(
      folder.saved("until"),
      closeTo(8, .2),
      reason: "It should go on for as long as it did",
    );
    expect(
      tester.shower.left,
      closeTo(block.left + by, 8),
      reason: "The block should be where it was let go",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(
      (folder.saved("from"), folder.saved("until")),
      (null, null),
      reason: "One undo should take back the whole drag",
    );
    expect(
      tester.shower.left,
      closeTo(block.left, .5),
      reason: "The block should be back where it was",
    );
  });

  for (final (what, act) in <(String, Future<void> Function(WidgetTester))>[
    ("clicked", (tester) => tester.tapAt(tester.shower.center)),
    (
      "dragged",
      (tester) => tester.dragFrom(tester.shower.center, const Offset(40, 0)),
    ),
  ]) {
    testWidgets("its settings come into view once it is $what", (tester) async {
      await tester.openRain(
        folder,
        before: [for (var at = 0; at < 30; at++) Knob.number("other$at", 1)],
      );
      final settings = find.textContaining("Second ");
      expect(
        settings.hitTestable(),
        findsNothing,
        reason: "All that comes before it should not leave room for it",
      );
      await act(tester);
      await tester.pumpAndSettle();
      expect(
        settings.hitTestable(),
        findsOneWidget,
        reason: "What it changes should be read beside it",
      );
    });
  }

  testWidgets("its ends are dragged on their own", (tester) async {
    await tester.openRain(folder);
    final block = tester.shower;
    await tester.dragAt(
      block.centerRight - const Offset(3, 0),
      tester.second * .3,
    );
    expect(
      [folder.saved("from") ?? 2.0, folder.saved("until")],
      [2.0, closeTo(7.5, .2)],
      reason: "Only the end should change",
    );
    await tester.dragAt(
      tester.shower.centerLeft + const Offset(3, 0),
      tester.second * 9,
    );
    expect(
      folder.saved("from"),
      folder.saved("until"),
      reason: "It should never begin after it ends",
    );
  });

  testWidgets("the arrow keys move it a little once it was clicked", (
    tester,
  ) async {
    await tester.openRain(folder);
    await tester.tapAt(tester.shower.center);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      folder.saved("from"),
      closeTo(2.05, 1e-6),
      reason: "It should begin a little later",
    );
  });

  testWidgets("a block that fails leaves the timeline alone", (tester) async {
    var told = 0;
    await tester.openRain(
      folder,
      rain: _rain(
        track: (_, _) {
          told++;
          throw StateError("no rain");
        },
      ),
    );
    expect(
      tester.takeException(),
      isStateError,
      reason: "Its maker should hear of it",
    );
    expect(told, greaterThan(0), reason: "The track should have been asked");
    expect(find.text("Shower"), findsNothing, reason: "There is no block");
    expect(find.text("fast"), findsWidgets, reason: "The rest should be there");
  });

  test("a clock is read along the talk, also where it stands still", () {
    final play = Playthrough(const [_Story()]);
    final reading = ClockReading(play, _story);
    for (final _ in reading.reading()) {}
    expect(
      [
        for (final at in [0.ms, 1.seconds, 2.seconds, 3.seconds])
          reading.at(at),
      ],
      [
        for (final it in [0, 5, 10, 11]) closeTo(it, .05),
      ],
      reason: "It should show what the slide shows then",
    );
    expect(
      [
        for (final it in [5.0, 11.0]) reading.when(it).inMilliseconds,
      ],
      [closeTo(1000, 10), closeTo(3000, 10)],
      reason: "It should find the moment back",
    );
    final again = ClockReading(play, _story);
    expect(
      again.reading(before: reading).length,
      0,
      reason: "Slides that did not change should not be played again",
    );
  });
}
