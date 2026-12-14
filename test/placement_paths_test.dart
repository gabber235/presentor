// Every way to a slide paints the same placements.
//
// The guarantee these tests state: reaching a position by a jump, by going
// back, by a resume or by a headless still paints what playing to it paints,
// from the first frame. It holds because a list stores only how much room
// each item takes and the world works every offset out at layout.
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

const _canvas = Size(1920, 1080);

final _rowSlot = Slot("paths row");
final _atOnceSlot = Slot("paths at once");
final _columnSlot = Slot("paths column");
final _filledSlot = Slot("paths filled");

/// A row that starts empty: its two items are shown at the second stage.
final _row = ItemList("paths row", _rowSlot.onPage, axis: Axis.horizontal, [
  const _Item("left"),
  const _Item("right"),
]);

/// A row that starts empty and is shown by the first step of its slide.
final _atOnce = ItemList(
  "paths at once",
  _atOnceSlot.onPage,
  axis: Axis.horizontal,
  [const _Item("now left"), const _Item("now right")],
);

/// A column whose first item shows as the slide turns in, as a title does.
final _column = ItemList(
  "paths column",
  _columnSlot.onPage,
  axis: Axis.vertical,
  [const _Item("title"), const _Item("body")],
);

/// A column whose second item is filled in the instant it is shown.
final _filled = ItemList(
  "paths filled",
  _filledSlot.onPage,
  axis: Axis.vertical,
  [
    const _Item("heading"),
    SignaledText(_late, style: const TextStyle(fontSize: 80)),
  ],
);
final _late = Signal.constant("", debugLabel: "paths_late");

class _Item extends StatelessWidget {
  const _Item(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 300, height: 120, child: Text(label));
}

class _Lead extends Slide {
  const _Lead();

  @override
  String get id => "_Lead";

  @override
  Widget build(BuildContext context) => const Center(child: Text("lead"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

class _EmptyStart extends Slide {
  const _EmptyStart();

  @override
  String get id => "_EmptyStart";

  @override
  Widget build(BuildContext context) =>
      SlotBox(_rowSlot, depth: SlotDepth.inPage);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(duration: 100.ms);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_row.visibility([0, 1], 200.ms));
    });
  }
}

class _TitleFirst extends Slide {
  const _TitleFirst();

  @override
  String get id => "_TitleFirst";

  @override
  Widget build(BuildContext context) =>
      SlotBox(_columnSlot, depth: SlotDepth.inPage);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(
    duration: 100.ms,
    beside: [
      _column.visibility([0], 100.ms),
    ],
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_column.visibility([0, 1], 200.ms));
    });
  }
}

class _FilledWhenShown extends Slide {
  const _FilledWhenShown();

  @override
  String get id => "_FilledWhenShown";

  @override
  Widget build(BuildContext context) =>
      SlotBox(_filledSlot, depth: SlotDepth.inPage);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(duration: 100.ms);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_filled.visibility([0], 100.ms));
    });
    yield* ref.stage("two", (ref) sync* {
      ref.set(_late, "1011 0100");
      yield* ref(_filled.visibility([0, 1], 400.ms));
    });
  }
}

class _ShowsAtOnce extends Slide {
  const _ShowsAtOnce();

  @override
  String get id => "_ShowsAtOnce";

  @override
  Widget build(BuildContext context) =>
      SlotBox(_atOnceSlot, depth: SlotDepth.inPage);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_atOnce.visibility([0, 1], 200.ms));
    });
  }
}

/// A room whose note starts beside its left anchor and is moved beside its
/// right one: both places name the anchor, never where it was measured.
final _roomSlot = Slot("paths room");
final _room = BoxActor("paths room", _roomSlot, (context) => const SizedBox());
BoxActor _inRoom(String name, Place place) =>
    BoxActor(name, place.inside(_room), (context) => _Item(name));
final _leftAnchor = _inRoom(
  "left anchor",
  const Place.align(Alignment(-0.6, 0)),
);
final _rightAnchor = _inRoom(
  "right anchor",
  const Place.align(Alignment(0.6, 0.4)),
);
final _note = _inRoom("note", Place.beside(_leftAnchor));

class _AnchoredNote extends Slide {
  const _AnchoredNote();

  @override
  String get id => "_AnchoredNote";

  @override
  Widget build(BuildContext context) => SlotBox(_roomSlot);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(
    duration: 100.ms,
    beside: [
      _room.to(_roomSlot.inside(ref.page), Duration.zero),
      for (final actor in [_room, _leftAnchor, _rightAnchor, _note])
        actor.fadeIn(duration: Duration.zero),
    ],
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_note.to(Place.beside(_rightAnchor), 200.ms, arc: true));
    });
  }
}

/// A graph that is rewired by its second stage: its nodes name the wiring,
/// never a layout worked out from a measured size.
final _boardSlot = Slot("paths board");
final BoxActor _board = BoxActor(
  "paths board",
  _boardSlot.onPage,
  (context) => _graph.edgeView(),
);
final GraphProperties _graph = GraphProperties(
  board: _board,
  nodeCount: 3,
  edges: const [(0, 1), (1, 2)],
  node: (context, index) => _Item("node $index"),
  debugLabel: "paths_graph",
);

class _RewiredGraph extends Slide {
  const _RewiredGraph();

  @override
  String get id => "_RewiredGraph";

  @override
  Widget build(BuildContext context) => SlotBox(_boardSlot);

  @override
  Turn turn(AnimationRef ref) => Turn.slide(
    duration: 100.ms,
    beside: [_board.fadeIn(duration: Duration.zero)],
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_graph.visibility(_graph.nodes, duration: 200.ms));
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref(
        _graph.rewire(
          const GraphWiring(nodes: [0, 1, 2], edges: [(0, 2), (2, 1)], seed: 3),
          200.ms,
        ),
      );
    });
  }
}

class _Next extends Slide {
  const _Next();

  @override
  String get id => "_Next";

  @override
  Widget build(BuildContext context) => const Center(child: Text("next"));

  @override
  Turn turn(AnimationRef ref) => Turn.slide(duration: 300.ms);

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }
}

const _emptyDeck = <Slide>[_Lead(), _EmptyStart(), _Next()];
const _atOnceDeck = <Slide>[_Lead(), _ShowsAtOnce(), _Next()];
const _titleDeck = <Slide>[_Lead(), _TitleFirst(), _Next()];
const _filledDeck = <Slide>[_Lead(), _FilledWhenShown(), _Next()];
const _anchoredDeck = <Slide>[_Lead(), _AnchoredNote(), _Next()];
const _graphDeck = <Slide>[_Lead(), _RewiredGraph(), _Next()];

Future<Presentor> _present(
  WidgetTester tester,
  List<Slide> slides, {
  int? initialSlide,
  int initialStage = 0,
}) async {
  tester.view
    ..physicalSize = _canvas
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Presentation(
        slides: slides,
        designSize: _canvas,
        positionMemory: PositionMemory.none,
        initialSlide: initialSlide,
        initialStage: initialStage,
      ),
    ),
  );
  return tester
      .widget<PresentationData>(find.byType(PresentationData).first)
      .presentor;
}

/// Where the actor that shows [label] stands in its world, in the frame just
/// painted, in canvas
/// pixels, or null when it is not in the tree. The transform the item pops
/// in with is left out: this is its placement.
Offset? _where(WidgetTester tester, String label) {
  final found = find.text(label, skipOffstage: false);
  if (found.evaluate().isEmpty) return null;
  var item = tester.renderObject(found);
  while (item.parent is! RenderWorld) {
    item = item.parent!;
  }
  final world = item.parent! as RenderWorld;
  final actor = (item.parentData! as WorldParentData).actor!;
  final placed = world.rectOf(actor, world);
  if (placed == null) return null;
  final corner = world.localToGlobal(placed.topLeft);
  return Offset(corner.dx.roundToDouble(), corner.dy.roundToDouble());
}

/// Pumps [count] frames and returns where [label] was in each, the frame
/// that is painted right after the action first.
Future<List<Offset?>> _frames(
  WidgetTester tester,
  String label, {
  int count = 40,
}) async {
  final seen = <Offset?>[];
  for (var frame = 0; frame < count; frame++) {
    await tester.pump(16.ms);
    seen.add(_where(tester, label));
  }
  return seen;
}

/// Pumps two seconds of frames, longer than any stage of these decks takes
/// to come to rest.
Future<void> _rest(WidgetTester tester) async {
  for (var frame = 0; frame < 125; frame++) {
    await tester.pump(16.ms);
  }
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) =>
    tester.sendKeyEvent(key);

/// Plays [slides] with the keys to the last stage of slide 1 and returns
/// where [label] rests there.
Future<Offset> _playToRest(
  WidgetTester tester,
  List<Slide> slides,
  String label, {
  required int presses,
}) async {
  await _present(tester, slides);
  await _rest(tester);
  for (var press = 0; press < presses; press++) {
    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _rest(tester);
  }
  return _where(tester, label)!;
}

String _trace(List<Offset?> frames) {
  final runs = <String>[];
  Offset? last;
  var count = 0;
  var first = true;
  void flush() {
    if (!first) runs.add("${last ?? "absent"} x$count");
  }

  for (final frame in frames) {
    if (first || frame != last) {
      flush();
      last = frame;
      count = 0;
      first = false;
    }
    count++;
  }
  flush();
  return runs.join(", ");
}

void main() {
  group("a row that starts empty", () {
    testWidgets("A1 playing: every frame of the turn away paints the row "
        "where it rested", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      final frames = await _frames(tester, "left");
      debugPrint("A1 rest $rest, turn: ${_trace(frames)}");
      expect(frames.nonNulls.toSet(), {rest});
    });

    testWidgets("A2 jump past it: the page beneath is never on stage in a "
        "live jump", (tester) async {
      final presentor = await _present(tester, _emptyDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.digit3);
      await _key(tester, LogicalKeyboardKey.enter);
      final frames = await _frames(tester, "left");
      debugPrint("A2 position ${presentor.position.value}: ${_trace(frames)}");
      expect(frames.nonNulls, isEmpty);
    });

    testWidgets("A3 back from the next slide: the row is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final frames = await _frames(tester, "left");
      debugPrint("A3 rest $rest, back: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("A4 resume at its last stage: the row is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _emptyDeck, initialSlide: 1, initialStage: 1);
      final frames = [_where(tester, "left"), ...await _frames(tester, "left")];
      debugPrint("A4 rest $rest, resume: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("A5 jump to it, then play its stage: the row is painted "
        "where playing from the start put it", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _emptyDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.digit2);
      await _key(tester, LogicalKeyboardKey.enter);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      final frames = await _frames(tester, "left");
      debugPrint("A5 rest $rest, jump then play: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("A6 headless: the first frame of the next slide's turn "
        "paints the row beneath where playing put it", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await tester.pumpWidget(const SizedBox());
      final deck = Deck(
        title: "paths",
        slides: _emptyDeck,
        designSize: _canvas,
      );
      final take = await tester.take(deck, 2);
      final first = _where(tester, "left");
      await take.seek(stage: 0, time: 300.ms);
      final later = _where(tester, "left");
      debugPrint("A6 rest $rest, +0.00s $first, +0.30s $later");
      expect(first, rest);
    });
  });

  group("a row that starts empty, further", () {
    testWidgets("A7 back from the next slide, then back a stage and on "
        "again: the row is where playing put it", (tester) async {
      final rest = await _playToRest(tester, _emptyDeck, "left", presses: 2);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      await _rest(tester);
      final stuck = _where(tester, "left");
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      debugPrint(
        "A7 rest $rest, after back $stuck, replayed "
        "${_where(tester, "left")}",
      );
      expect(_where(tester, "left"), rest);
    });

    testWidgets("A8 playing into a slide that shows its row with its "
        "first step: the row is centred", (tester) async {
      await _present(tester, _atOnceDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      final frames = await _frames(tester, "now left");
      debugPrint("A8 playing in: ${_trace(frames)}");
      expect(frames.toSet(), {const Offset(440, 480)});
    });
  });

  group("a column that shows its title from the start", () {
    testWidgets("B1 playing: every frame of the turn away paints the body "
        "where it rested", (tester) async {
      final rest = await _playToRest(tester, _titleDeck, "body", presses: 1);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      final frames = await _frames(tester, "body");
      debugPrint("B1 rest $rest, turn: ${_trace(frames)}");
      expect(frames.nonNulls.toSet(), {rest});
    });

    testWidgets("B2 jump to it: the body is painted where playing put it, "
        "from the first frame", (tester) async {
      final rest = await _playToRest(tester, _titleDeck, "body", presses: 1);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _titleDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.digit2);
      await _key(tester, LogicalKeyboardKey.enter);
      final frames = await _frames(tester, "body");
      debugPrint("B2 rest $rest, jump: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("B3 back from the next slide: the body is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _titleDeck, "body", presses: 1);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final frames = await _frames(tester, "body");
      debugPrint("B3 rest $rest, back: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("B4 resume on it: the body is painted where playing put "
        "it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _titleDeck, "body", presses: 1);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _titleDeck, initialSlide: 1);
      final frames = [_where(tester, "body"), ...await _frames(tester, "body")];
      debugPrint("B4 rest $rest, resume: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("B5 headless: the first frame of the next slide's turn "
        "paints the body beneath where playing put it", (tester) async {
      final rest = await _playToRest(tester, _titleDeck, "body", presses: 1);
      await tester.pumpWidget(const SizedBox());
      final deck = Deck(
        title: "paths",
        slides: _titleDeck,
        designSize: _canvas,
      );
      final take = await tester.take(deck, 2);
      final first = _where(tester, "body");
      await take.seek(stage: 0, time: Animator.timeOf(1));
      final second = _where(tester, "body");
      debugPrint("B5 rest $rest, +0.00s $first, one frame on $second");
      expect(first, rest);
    });
  });

  group("an item filled in the instant it is shown", () {
    testWidgets("C1 playing: the item is never painted far from where it "
        "rests", (tester) async {
      final presentor = await _present(tester, _filledDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      final seen = <(Offset?, double)>[];
      for (var frame = 0; frame < 60; frame++) {
        await tester.pump(16.ms);
        seen.add((
          _where(tester, "1011 0100"),
          presentor.signals.read(_filled.items[1].presence),
        ));
      }
      final rest = seen.last.$1!;
      final travel = (seen.first.$1! - rest).distance;
      final visibleFar = [
        for (final (index, (where, opacity)) in seen.indexed)
          if (opacity > 0 && (where! - rest).distance > travel / 10)
            "frame $index: $where at $opacity",
      ];
      debugPrint(
        "C1 rest $rest, all: ${_trace([for (final (where, _) in seen) where])}, "
        "visible far from rest: $visibleFar",
      );
      expect(
        visibleFar,
        isEmpty,
        reason:
            "The item should wait until its room looks there (Spring.there), "
            "so it only shows within a tenth of the way from where it rests",
      );
    });

    testWidgets("C2 headless: the still of the stage paints the item where "
        "playing put it", (tester) async {
      await _present(tester, _filledDeck);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      final rest = _where(tester, "1011 0100");
      await tester.pumpWidget(const SizedBox());
      final deck = Deck(
        title: "paths",
        slides: _filledDeck,
        designSize: _canvas,
      );
      final take = await tester.take(deck, 1);
      await take.seek(stage: 1, time: 10.seconds);
      final still = _where(tester, "1011 0100");
      debugPrint("C2 playing $rest, still $still");
      expect(still, rest);
    });

    testWidgets("C3 back to it from the next slide: the item is painted "
        "where playing put it", (tester) async {
      await _present(tester, _filledDeck);
      await _rest(tester);
      for (var press = 0; press < 2; press++) {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        await _rest(tester);
      }
      final rest = _where(tester, "1011 0100");
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final frames = await _frames(tester, "1011 0100");
      debugPrint("C3 rest $rest, back: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });
  });

  group("an item anchored to another", () {
    testWidgets("D1 back from the next slide: the note is painted on the "
        "anchor playing moved it to, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _anchoredDeck, "note", presses: 2);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final frames = await _frames(tester, "note");
      debugPrint("D1 rest $rest, back: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("D2 resume at its last stage: the note is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _anchoredDeck, "note", presses: 2);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _anchoredDeck, initialSlide: 1, initialStage: 1);
      final frames = [_where(tester, "note"), ...await _frames(tester, "note")];
      debugPrint("D2 rest $rest, resume: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("D3 headless: the still of the stage paints the note where "
        "playing put it", (tester) async {
      final rest = await _playToRest(tester, _anchoredDeck, "note", presses: 2);
      await tester.pumpWidget(const SizedBox());
      final deck = Deck(
        title: "paths",
        slides: _anchoredDeck,
        designSize: _canvas,
      );
      final take = await tester.take(deck, 1);
      await take.seek(stage: 1, time: 10.seconds);
      final still = _where(tester, "note");
      debugPrint("D3 playing $rest, still $still");
      expect(still, rest);
    });
  });

  group("a graph that is rewired", () {
    testWidgets("G1 back from the next slide: a node is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _graphDeck, "node 2", presses: 2);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      await _rest(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final frames = await _frames(tester, "node 2");
      debugPrint("G1 rest $rest, back: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });

    testWidgets("G2 resume at its last stage: a node is painted where "
        "playing put it, from the first frame", (tester) async {
      final rest = await _playToRest(tester, _graphDeck, "node 2", presses: 2);
      await tester.pumpWidget(const SizedBox());
      await _present(tester, _graphDeck, initialSlide: 1, initialStage: 1);
      final frames = [
        _where(tester, "node 2"),
        ...await _frames(tester, "node 2"),
      ];
      debugPrint("G2 rest $rest, resume: ${_trace(frames)}");
      expect(frames.toSet(), {rest});
    });
  });

  group("nothing measured is stored in the world", () {
    for (final (name, slides) in [
      ("a row that starts empty", _emptyDeck),
      ("a column that shows its title", _titleDeck),
      ("an item filled when shown", _filledDeck),
      ("an item anchored to another", _anchoredDeck),
      ("a graph that is rewired", _graphDeck),
    ]) {
      testWidgets("W $name: a live talk holds the world a play without "
          "widgets holds at the same position", (tester) async {
        final live = await _present(tester, slides);
        await _rest(tester);
        final presses = Playthrough(slides).stageCount(1);
        for (var press = 0; press < presses; press++) {
          await _key(tester, LogicalKeyboardKey.arrowRight);
          await _rest(tester);
        }
        final unbuilt = Presentor(
          signals: Signals(),
          slides: slides,
          start: PresentationPosition(1, presses - 1),
        );
        addTearDown(unbuilt.dispose);

        expect(live.position.value, unbuilt.position.value);
        expect(
          _world(live.signals, among: unbuilt.signals),
          _world(unbuilt.signals, among: live.signals),
          reason:
              "Laying a page out should not write anything into the "
              "signals, so a jump, which plays before the page is built, "
              "starts from the same world as playing does",
        );
      });
    }
  });
}

/// Every labelled value of [signals], and of every signal [among] holds,
/// by label.
Map<String, String> _world(Signals signals, {required Signals among}) => {
  for (final signal in {...signals.debugValues.keys, ...among.debugValues.keys})
    ?signal.debugLabel: "${signals.read(signal)}",
};
