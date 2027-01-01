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
  spans: _spansOf(edit),
);

List<KnobEdit<KnobSpan>> _spansOf(KnobEdit<KnobValues> edit) => [
  edit.part(
    (values) => KnobSpan(values.read(_from), values.read(_until)),
    (values, span) => values.having(_from, span.start).having(_until, span.end),
    label: "Shower",
  ),
];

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

final _volume = Knob.number("volume", 3);

/// A control that is no panel, with what every control has.
class _Volume implements StudioControl {
  const _Volume();

  @override
  String get label => "Volume";

  @override
  List<Knob<Object>> get knobs => [_volume];

  @override
  List<StudioControl> get handled => const [];

  @override
  Widget build(BuildContext context, KnobEdit<KnobValues> edit) => KnobButton(
    "Louder",
    onPressed: () => edit.of(_volume).set(edit.of(_volume).value + 1),
  );

  @override
  Widget? buildHandle(BuildContext context, KnobEdit<KnobValues> edit) => null;
}

/// A slide on which the story goes where each of [to] says, a second each. It
/// begins at [from], and starts again there before every stage but the first
/// where it [resets].
class _Told extends Slide {
  const _Told(this.id, this.to, {this.from = 0, this.resets = false});

  @override
  final String id;
  final List<double> to;
  final double from;
  final bool resets;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    ref.set(_story, from);
    for (final (index, to) in to.indexed) {
      yield ref.stage(
        "s$index",
        (ref) => [
          if (resets && index > 0) _story.set(from),
          _story(to, 1.seconds, curve: Curves.linear),
        ],
      );
    }
  }
}

List<ClockRun> _runsOf(List<Slide> slides, [Signal<double>? clock]) {
  final reading = ClockReading(Playthrough(slides), clock ?? _story);
  for (final _ in reading.reading()) {}
  return reading.runs;
}

/// From when to when a block lies, in tenths of a second.
(int, int) _tenths(({Duration start, Duration end}) place) => (
  (place.start.inMilliseconds / 100).round(),
  (place.end.inMilliseconds / 100).round(),
);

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

  testWidgets("a control of its own needs to know nothing of blocks", (
    tester,
  ) async {
    final studio = await tester.openRain(folder, before: const [_Volume()]);
    expect(find.text("Louder"), findsOneWidget, reason: "It should show");
    expect(
      find.text("Shower"),
      findsOneWidget,
      reason: "Only one that has blocks should have them",
    );
    await tester.tap(find.text("Louder"));
    await tester.pumpAndSettle();
    expect(
      (folder.saved("volume"), studio.isChanged(const _Volume())),
      (4, true),
      reason: "It should change its knob as any control does",
    );
  });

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
          reading.runs.single.at(at),
      ],
      [
        for (final it in [0, 5, 10, 11]) closeTo(it, .05),
      ],
      reason: "It should show what the slide shows then",
    );
    expect(
      [
        for (final it in [5.0, 11.0])
          reading.runs.single.when(it).inMilliseconds,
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

  group("a clock", () {
    const span = KnobSpan(2, 6);

    test("that runs backwards has its blocks the other way around", () {
      final run = _runsOf(const [
        _Told("Back", [0], from: 10),
      ]).single;
      expect(
        (run.isBackwards, _tenths(run.place(span))),
        (true, (4, 8)),
        reason: "Second 6 comes before second 2 there",
      );
      for (final seconds in [9.0, 6.0, 2.0, .5]) {
        expect(
          run.at(run.when(seconds)),
          closeTo(seconds, .01),
          reason: "Second $seconds should be where it is said to be",
        );
      }
      expect(
        [run.when(12), run.when(-2) - run.end].map((at) => at.inMilliseconds),
        [closeTo(-2000, 40), closeTo(2000, 200)],
        reason: "Before and after the talk it should go on backwards",
      );
    });

    test("that turns has a stretch for each way", () {
      final runs = _runsOf(const [
        _Told("Turn", [10, 0]),
      ]);
      expect(
        [for (final run in runs) (run.isBackwards, _tenths(run.place(span)))],
        [(false, (2, 6)), (true, (14, 18))],
        reason: "The block should be on the way there and on the way back",
      );
    });

    test("that starts again has a stretch for each time", () {
      final runs = _runsOf(const [
        _Told("Again", [10, 10, 10], resets: true),
      ]);
      expect(
        [for (final run in runs) (run.isBackwards, _tenths(run.place(span)))],
        [(false, (2, 6)), (false, (12, 16)), (false, (22, 26))],
        reason: "Setting it back is not running backwards",
      );
    });

    test("that stands still goes on in the same stretch", () {
      final run = _runsOf(const [
        _Told("Pause", [4, 4, 8]),
      ]).single;
      expect(_tenths(run.place(span)), (
        5,
        25,
      ), reason: "A block lasts through the pause");
    });

    test("that never moves takes any block", () {
      final run = _runsOf(const [
        _Told("Still", [3, 3], from: 3),
      ]).single;
      expect(
        (run.when(3), run.at(1.seconds)),
        (Duration.zero, 3.0),
        reason: "It shows one second only",
      );
    });

    test("that comes by twice is taken where the talk is looked at", () {
      final play = Playthrough(const [
        _Told("One", [10, 10], resets: true),
        _Told("Two", [10]),
      ]);
      final reading = ClockReading(play, _story);
      for (final _ in reading.reading()) {}
      const one = (start: Duration.zero, end: Duration(seconds: 2));
      const two = (start: Duration(seconds: 2), end: Duration(seconds: 3));
      int startOf(Duration near, ({Duration start, Duration end}) slide) =>
          _tenths(reading.runOf(span, near: near, slide: slide).place(span)).$1;
      expect(
        [
          startOf(500.ms, one),
          startOf(1500.ms, one),
          startOf(2500.ms, two),
          startOf(1990.ms, one),
        ],
        [2, 12, 22, 12],
        reason: "It should be on the slide shown, nearest the playhead",
      );
      expect(
        startOf(500.ms, two),
        22,
        reason: "The slide that is shown goes before what is near",
      );
    });

    test("that shows no number for a while is read around it", () {
      final odd = Signal<double>.derived((signals) {
        final now = signals.read(_story);
        return now > 4 && now < 5 ? double.nan : now;
      }, initialValue: 0.0);
      final run = _runsOf(const [
        _Told("Odd", [10]),
      ], odd).single;
      expect(_tenths(run.place(span)), (
        2,
        6,
      ), reason: "What it does show is enough");
    });
  });

  testWidgets("a block of a clock that runs backwards follows the pointer", (
    tester,
  ) async {
    final back = Signal<double>.derived(
      (signals) => 12 - signals.read(_story),
      initialValue: 12.0,
      debugLabel: "back",
    );
    final studio = await tester.openRain(
      folder,
      rain: _rain(
        track: (_, edit) => KnobTrack(clock: back, spans: _spansOf(edit)),
      ),
    );
    studio.toggleSnap();
    final block = tester.shower;
    final second = block.width / .8;
    await tester.dragAt(block.center, second * .3);
    expect(
      tester.shower.left,
      closeTo(block.left + second * .3, 8),
      reason: "It should be where it was let go",
    );
    expect(
      [folder.saved("from"), folder.saved("until")],
      [closeTo(.5, .2), closeTo(4.5, .2)],
      reason: "Later in the talk is earlier on that clock",
    );
    final moved = tester.shower;
    await tester.dragAt(moved.centerRight - const Offset(3, 0), -second * .3);
    expect(
      [folder.saved("from"), folder.saved("until")],
      [closeTo(.8, .1), closeTo(4.5, .2)],
      reason: "Its right side is where it begins",
    );
    final from = folder.saved("from")! as double;
    await tester.tapAt(tester.shower.center);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      folder.saved("from"),
      closeTo(from - .05, 1e-6),
      reason: "The arrow to the right should move it to the right",
    );
  });

  testWidgets("a clock that fails is told of once and leaves Studio up", (
    tester,
  ) async {
    var asked = 0;
    final broken = Signal<double>.derived((signals) {
      if (signals.read(_story) < 3) return 1.0;
      asked++;
      throw StateError("no time");
    }, initialValue: 0.0);
    await tester.openRain(
      folder,
      rain: _rain(
        track: (_, edit) => KnobTrack(clock: broken, spans: _spansOf(edit)),
      ),
    );
    expect(
      tester.takeException(),
      isStateError,
      reason: "Its maker should hear of it",
    );
    final before = asked;
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(16.ms);
    }
    expect(asked, before, reason: "It should not be tried on every frame");
    expect(find.text("Shower"), findsNothing, reason: "It has no place");
    folder
      ..save("from", 1)
      ..follow();
    await tester.pumpAndSettle();
    expect(
      tester.takeException(),
      isNull,
      reason: "After a change it should not be told again",
    );
    expect(find.text("fast"), findsWidgets, reason: "The rest should be there");
  });
}
