import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/shot.dart" show LegEdit, Sight;
import "package:presentor_3d/src/studio/path_knob.dart";

import "studio_stand.dart";

final _seconds = Signal.constant(0.0, debugLabel: "seconds");
final _room = Space(
  "room",
  follows: Signal.derived(
    (signals) =>
        _flight.edited(signals.read(_camera)).at(signals.read(_seconds)),
    initialValue: _flight.from,
  ),
  shines: Signal.derived(
    (signals) => signals.read(_seconds) < 6
        ? signals.read(_early).copyWith(turn: signals.read(_early).turn + 30)
        : signals.read(_late),
    initialValue: const Light(),
  ),
);
final Knob<PathEdits> _camera = _room.pathKnob("camera");
final Knob<Light> _early = _room.lightKnob("early", const Light(turn: -40));
final Knob<Light> _late = _room.lightKnob("late", const Light(turn: 60));
final _box = Solid(
  "box",
  const Spot(480, 270),
  (read) => const Shape.box(200, 120, 60, surface: Surface(Color(0xff2f6fb0))),
  space: _room,
  follows: Signal.derived(
    (signals) => const Spot(420, 300, turn: 30).changed(signals.read(_moved)),
    initialValue: const Spot(420, 300, turn: 30),
  ),
);
final Knob<Spot> _moved = _box.spotKnob("moved", const Spot(0, 0));

const _flight = ShotPath(
  Shot.at(300, 270, height: 600, tilt: 50, lens: 40),
  [
    ShotLeg(
      2,
      4,
      Shot.at(480, 270, height: 500, turn: 30, tilt: 55, lens: 40),
      name: "near",
    ),
    ShotLeg(
      5,
      4,
      Shot.at(600, 200, height: 800, turn: -20, tilt: 40, lens: 50),
      name: "far",
    ),
    ShotLeg(
      12,
      2,
      Shot.at(300, 100, height: 400, tilt: 60, lens: 40),
      name: "late",
    ),
  ],
  leads: 0,
  leans: 0,
);

class _Flight extends Slide {
  const _Flight();

  @override
  String get id => "flight";

  @override
  bool get hasFooter => false;

  @override
  List<StudioControl> get controls => [_camera, _early, _late, _moved];

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final (name, at) in [("early", 4.6), ("rest", 10.0)]) {
      yield ref.stage(name, (ref) sync* {
        yield [
          _room.fadeIn(duration: 0.ms),
          _box.fadeIn(duration: 0.ms),
          _seconds(at, 0.ms),
        ].all();
      });
    }
  }
}

const _page = Size(960, 540);

Sight _sightAt(ShotPath path, double seconds) =>
    path.at(seconds).resolve(_page, (_) => null);

void _expectSame(Sight now, Sight before, String reason) {
  expect(now.eye.distanceTo(before.eye), lessThan(1e-3), reason: reason);
  expect(
    [now.turn, now.tilt, now.lens, now.roll],
    [
      for (final value in [before.turn, before.tilt, before.lens, before.roll])
        closeTo(value, 1e-3),
    ],
    reason: reason,
  );
}

PathEdits _saved(StudioStandState studio) => studio.read(_camera);

void main() {
  test("a path without changes is the path of the code itself", () {
    expect(
      _flight.edited(const PathEdits()),
      same(_flight),
      reason: "A talk nobody changed should cost and show nothing else",
    );
  });

  test("only the shots that are changed are saved, by their names", () {
    final edits = _flight.timed(const PathEdits(), 1, const KnobSpan(4.5, 9));
    final saved = jsonDecode(jsonEncode(_camera.kind.save(edits)));
    expect(saved, {
      "far": {"start": -.5, "length": .5},
    }, reason: "Only what differs should be in the file");
    expect(
      _camera.kind.load(saved as Object),
      edits,
      reason: "It should come back as it was",
    );
    expect(
      _camera.problemOf({"far": "later"}),
      isNotNull,
      reason: "Something else is no change of a shot",
    );
  });

  test("two versions of one shot read differently", () {
    String say(LegEdit edit) =>
        _camera.kind.show(const PathEdits().having("far", edit));
    expect(
      say(const LegEdit(turn: -12, far: 1.2)),
      "far: Turn +12°, Distance +0.2 ×",
      reason: "A person should see what was changed of the shot",
    );
    expect(
      say(const LegEdit(start: -.5, length: .5)),
      "far: Starts -0.5 s, Lasts +0.5 s",
      reason: "Another change of the same shot should read as another one",
    );
  });

  test("the shots two people changed are kept side by side", () {
    final kind = _camera.kind;
    Map<String, Object?> saved(Map<String, LegEdit> shots) =>
        kind.save(
              shots.entries.fold(
                const PathEdits(),
                (all, one) => all.having(one.key, one.value),
              ),
            )
            as Map<String, Object?>;
    const near = LegEdit(turn: 5);
    const far = LegEdit(tilt: 7);
    final met = meetParts(
      saved({"near": const LegEdit(turn: 2)}),
      saved({"near": near}),
      saved({"near": const LegEdit(turn: 2), "far": far}),
    );
    expect(kind.hasParts, isTrue, reason: "A path is a map of its shots");
    expect(met.ours, met.theirs, reason: "Nobody should have to choose");
    expect(
      kind.load(met.ours),
      const PathEdits().having("near", near).having("far", far),
      reason: "Both shots should hold what was made of them",
    );
  });

  test("a move begins and ends where it is put, in the order of the code", () {
    final later = _flight.edited(
      _flight.timed(const PathEdits(), 0, const KnobSpan(3, 7)),
    );
    expect(
      later.spanOf(0),
      const KnobSpan(3, 7),
      reason: "It should go on in the time it was given",
    );
    _expectSame(
      _sightAt(later, 20),
      _sightAt(_flight, 20),
      "Where the camera ends up should not change with the times",
    );
    final far = _flight.edited(
      _flight.timed(const PathEdits(), 0, const KnobSpan(9, 13)),
    );
    expect(
      far.spanOf(0).start,
      5,
      reason: "It should not leave after the one that comes next",
    );
    expect(
      far.spanOf(0).end,
      9,
      reason: "It should take as long as it did when it is only moved",
    );
  });

  test("a shot the code no longer has is left out", () {
    final path = _flight.edited(
      _camera.kind.load(const {
        "gone": {"turn": 20.0},
      }),
    );
    _expectSame(
      _sightAt(path, 7),
      _sightAt(_flight, 7),
      "What was changed of another shot should change nothing",
    );
  });

  testWidgets("what is in the middle goes along with a drag", (tester) async {
    final studio = await tester.stand(const _Flight(), stage: 0);
    for (final tool in ["Look around", "Move"]) {
      final before = tester.space.sight;
      final middle = before.middle;
      const by = Offset(60, -30);
      await tester.pull("Camera, $tool", by);
      final (seen, _) = tester.space.sight.project(middle, _page)!;
      expect(
        seen,
        within<Offset>(distance: 2.5, from: _page.center(Offset.zero) + by),
        reason: "$tool should keep what was dragged under the pointer",
      );
    }
    expect(studio.kept, 2, reason: "Each drag should be one step to undo");
    expect(
      _saved(studio).toString(),
      "PathEdits(near)",
      reason: "The shot there is most of in the picture should be changed",
    );
  });

  testWidgets("a changed shot leaves the picture before it alone", (
    tester,
  ) async {
    final studio = await tester.stand(const _Flight(), stage: 0);
    await tester.pull("Camera, Closer", const Offset(0, -60));
    final path = _flight.edited(_saved(studio));
    expect(
      _sightAt(path, 5).distance,
      lessThan(_sightAt(_flight, 5).distance * .95),
      reason: "Up should bring the camera closer",
    );
    _expectSame(
      _sightAt(path, 1.9),
      _sightAt(_flight, 1.9),
      "Before the camera leaves for that shot nothing should change",
    );
    _expectSame(
      _sightAt(path, 9.5),
      _sightAt(_flight, 9.5),
      "Once it has gone on to the next one nothing should change",
    );
  });

  testWidgets("going around keeps the middle in the middle", (tester) async {
    await tester.stand(const _Flight());
    final before = tester.space.sight;
    await tester.pull("Camera, Go around", const Offset(80, 0));
    final now = tester.space.sight;
    expect(
      now.middle.distanceTo(before.middle),
      lessThan(.05),
      reason: "The camera should go around what it looks at",
    );
    expect(
      (now.turn - before.turn).abs(),
      closeTo(24, .5),
      reason: "It should go on for as long as it is dragged",
    );
  });

  testWidgets("on the map the camera is put somewhere else", (tester) async {
    await tester.stand(const _Flight(), settings: [_camera]);
    final before = tester.space.sight;
    final start = tester.dot("Camera");
    await tester.pull("Camera", const Offset(20, 0));
    final now = tester.space.sight;
    expect(
      now.eye.x,
      greaterThan(before.eye.x + .2),
      reason: "Right on the map should be right on the page",
    );
    expect(
      now.eye.y,
      closeTo(before.eye.y, .02),
      reason: "On the map it should stay as high as it was",
    );
    expect(
      (now.turn - before.turn).abs(),
      lessThan(.1),
      reason: "It should keep looking the same way",
    );
    expect(start, isNot(Offset.zero), reason: "The map should have been shown");

    await tester.pull("Camera, Look at", const Offset(25, 10));
    final turned = tester.space.sight;
    expect(
      turned.eye.distanceTo(now.eye),
      lessThan(.05),
      reason: "Turning the camera should leave it where it is",
    );
    expect(
      (turned.turn - now.turn).abs(),
      greaterThan(2),
      reason: "It should look another way",
    );
  });

  testWidgets("of the lights that take turns only the one that shines has a "
      "handle", (tester) async {
    await tester.stand(const _Flight(), stage: 0);
    expect(gripOf("Early"), findsOneWidget, reason: "The early one shines now");
    expect(gripOf("Late"), findsNothing, reason: "The late one does not yet");
    final start = tester.dot("Early");
    const by = Offset(70, 40);
    await tester.pull("Early", by);
    expect(
      tester.dot("Early"),
      within<Offset>(distance: 1.5, from: start + by),
      reason: "A light that is turned further still follows the pointer",
    );

    await tester.stand(const _Flight());
    expect(gripOf("Late"), findsOneWidget, reason: "Now the late one shines");
    expect(gripOf("Early"), findsNothing, reason: "The early one is over");
  });

  testWidgets("a solid with a place of its own is moved from there", (
    tester,
  ) async {
    final studio = await tester.stand(const _Flight());
    final start = tester.dot("Moved");
    const by = Offset(50, 20);
    await tester.pull("Moved", by);
    expect(
      tester.dot("Moved"),
      within<Offset>(distance: 2, from: start + by),
      reason: "It should be where the pointer let it go",
    );
    final moved = studio.read(_moved);
    expect(
      moved.x,
      isNot(closeTo(420, 60)),
      reason: "Only the change should be kept, not the place itself",
    );
    expect(
      (moved.turn, moved.scale),
      (0, 1),
      reason: "Only what was dragged should change",
    );
  });

  test("a change of a place is told back from both places", () {
    const code = Spot(100, 50, z: 20, turn: 40);
    const change = Spot(12, -8, z: 5, turn: 15);
    final back = code.changed(change).changeOf(code);
    expect(
      [back.x, back.y, back.z, back.turn],
      [
        for (final it in [12, -8, 5, 15]) closeTo(it, 1e-6),
      ],
      reason: "The change should come out as it went in",
    );
    expect(
      code.changed(const Spot(0, 0)),
      code,
      reason: "No change should leave the place as it is",
    );
  });
}
