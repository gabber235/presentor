import "dart:convert";
import "dart:math";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/shot.dart" show LegEdit, Sight;
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:presentor_3d/src/studio/path_map.dart";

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
final Knob<PathEdits> _camera = _room.pathKnob("camera", _flight);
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

final _flight = ShotPath(
  const Shot.at(300, 270, height: 600, tilt: 50, lens: 40),
  const [
    ShotLeg(
      2,
      4,
      Shot.at(480, 270, height: 500, turn: 30, tilt: 55, lens: 40),
      name: "Near the box",
      id: "near",
    ),
    ShotLeg(
      5,
      4,
      Shot.at(600, 200, height: 800, turn: -20, tilt: 40, lens: 50),
      name: "Far away",
      id: "far",
    ),
    ShotLeg(
      12,
      2,
      Shot.at(300, 100, height: 400, tilt: 60, lens: 40),
      name: "Late",
      id: "late",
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

  test("only the shots that are changed are saved, by their ids", () {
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
      'Studio can\'t read the edits for shot "Far away".',
      reason: "Something else is no change of a shot",
    );
    expect(
      _camera.problemOf({
        "far": {"turn": 3, "far": "2", "lean": null, "start": true},
      }),
      "Studio can't read the number for Starts at and Distance.",
      reason: "Only what is wrong should be named, as the settings call it",
    );
  });

  test("two versions of one shot read differently", () {
    String say(LegEdit edit) =>
        _camera.kind.show(const PathEdits().having("far", edit));
    expect(
      say(const LegEdit(turn: -12, far: 1.2)),
      "Far away: Turn +12°, Distance 1.2 ×",
      reason: "A person should see what was changed of the shot",
    );
    expect(
      say(const LegEdit(start: -.5, length: .5)),
      "Far away: Starts 0.5 s earlier, Lasts 0.5 s longer",
      reason: "Another change of the same shot should read as another one",
    );
    expect(
      [
        for (final by in [.25, -.25])
          say(
            LegEdit(
              start: by,
              length: by,
              aside: by,
              up: by,
              back: by,
              far: 1 + by,
              lens: by * 20,
            ),
          ),
      ],
      [
        "Far away: Starts 0.25 s later, Lasts 0.25 s longer, Right 0.25 ×, "
            "Up 0.25 ×, Back 0.25 ×, Distance 1.25 ×, Lens 5° wider",
        "Far away: Starts 0.25 s earlier, Lasts 0.25 s less, Left 0.25 ×, "
            "Down 0.25 ×, Forward 0.25 ×, Distance 0.75 ×, Lens 5° narrower",
      ],
      reason: "Each way should have its own word and no sign",
    );
    expect(
      [
        say(const LegEdit(start: 2.0000001)),
        say(const LegEdit(turn: -12.0000001)),
      ],
      ["Far away: Starts 2.0000001 s later", "Far away: Turn +12.0000001°"],
      reason: "What rounding would lose should be there, once",
    );
    expect(
      _camera.kind.show(
        const PathEdits().having("gone", const LegEdit(tilt: 3)),
      ),
      "gone (missing shot): Tilt +3°",
      reason: "A shot the code no longer has only has its id left",
    );
  });

  test("two versions never read the same where they are not", () {
    final twins = PathKind(
      _room,
      ShotPath(_flight.from, [
        for (final (at, id) in ["a", "b"].indexed)
          ShotLeg(at * 4.0, 4, _flight.legs[at].to, name: "shore", id: id),
      ]),
    );
    String say(Object saved) => twins.show(twins.load(saved));
    expect(
      [
        for (final id in ["a", "b"])
          say({
            id: {"start": 2},
          }),
      ],
      ["shore (a): Starts 2 s later", "shore (b): Starts 2 s later"],
      reason: "Two shots with one name are still two shots",
    );
    expect(
      [
        for (final angle in [9, 50, null])
          say({
            "gone": {"angle": angle},
          }),
      ],
      [
        for (final angle in [9, 50, null]) "gone (missing shot): angle $angle",
      ],
      reason: "What Presentor does not know yet should read as it was saved",
    );
    expect(
      {
        for (final up in [.0011, .0014])
          say({
            "a": {"up": up},
          }),
      },
      hasLength(2),
      reason: "A small difference is one too",
    );
  });

  test("no two versions read the same, whatever their shots are called", () {
    final ways = {
      "a": "shore",
      "b": "pier",
      "c": "pier",
      "d": "pier (b)",
      "e": "boat: Starts 2 s later; pier",
      "f": "gone (missing shot)",
      "g": 'quay ("b")',
      "h h": "pier",
      "i": "quay\nside",
      "j": r"quay\nside",
      "k": "boat\nStarts 2 s later\npier",
    };
    final knob = Space("harbour").pathKnob(
      "ways",
      ShotPath(_flight.from, [
        for (final (at, MapEntry(key: id, value: name)) in ways.entries.indexed)
          ShotLeg(at * 4.0, 4, const Shot.page(), name: name, id: id),
      ]),
    );
    final versions = <Map<String, Object?>>[
      {},
      for (final id in [
        ...ways.keys,
        ...ways.values.toSet(),
        "gone",
        'gone" (missing shot)',
        "pier (c)",
        "boat",
      ])
        for (final change in <Map<String, Object?>>[
          {"start": 2},
          {"start": 2.0000001},
          {"start": 1e30},
          {"start": 1e300},
          {"start": -2},
          {"start": 1e-9},
          {"start": -1e-9},
          {"length": 2},
          {"length": -2},
          {"far": 1.5},
          {"far": 1.50000001},
          {"far": .5},
          for (final part in ["aside", "up", "back", "turn", "tilt", "lens"])
            for (final by in [2, -2, 2.0000001]) {part: by},
          {"start": 2, "angle": 9},
          {"start": 2, "angle": "9"},
          {"start": 2, "angle 9, lamp": 9},
          {"start": 2, "angle": 9, "lamp": 9},
          {"start": "2"},
          {
            "start": ["2"],
          },
          {
            "start": [2],
          },
        ])
          {id: change},
      {
        "b": {"start": 2},
        "c": {"start": 2},
      },
    ];
    final kind = knob.kind as PathKind;
    String onCard(Map<String, Object?> version) {
      if (knob.problemOf(version) != null) return knob.describe(version);
      final said = kind.partsOf(kind.load(version));
      return [
        for (final (:name, :words) in said?.parts ?? const []) ...[name, words],
      ].join("\n");
    }

    for (final say in [knob.describe, onCard]) {
      final read = <String, Object>{};
      for (final version in versions) {
        final words = say(version);
        expect(
          read[words],
          isNull,
          reason: '"$words" should be $version and nothing else',
        );
        read[words] = version;
      }
    }
  });

  test("the shots of every version are in the order of the path", () {
    final kind = _camera.kind as PathKind;
    final said = kind.partsOf(
      kind.load(const {
        "gone": {"tilt": 1},
        "late": {"tilt": 2},
        "near": {"back": .5},
      }),
    )!;
    expect(said.parts.map((part) => part.name), [
      "Near the box",
      "Late",
      "gone (missing shot)",
    ], reason: "The same shot should be found at the same place on each card");
    expect(
      said.note,
      "1 × is the original distance from the camera to the point it looks at.",
      reason: "The camera itself moved, which is measured in that",
    );
    expect(
      kind
          .partsOf(
            kind.load(const {
              "near": {"far": 2},
            }),
          )!
          .note,
      isNull,
      reason: "A shot that only looks farther needs no such note",
    );
  });

  test("a shot without a name is called by its place", () {
    expect(
      ShotPath(_flight.from, const [
        ShotLeg(0, 1, Shot.page(), id: "a"),
        ShotLeg(2, 1, Shot.page(), id: "b"),
      ]).names,
      ["Opening shot", "Shot 1", "Shot 2"],
      reason: "A shot is a view, and a move is the way to it",
    );
  });

  test("what Presentor knows nothing of stays as it is, also null", () {
    const saved = {
      "far": {"color": null, "start": 2.0},
    };
    expect(
      _camera.kind.save(_camera.kind.load(saved)),
      saved,
      reason: "Another version may mean something by it",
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
    final met = const PartsRule().meet(
      saved({"near": const LegEdit(turn: 2)}),
      saved({"near": near}),
      saved({"near": const LegEdit(turn: 2), "far": far}),
    );
    expect(met.ours, met.theirs, reason: "Nobody should have to choose");
    expect(
      kind.load(met.ours),
      const PathEdits().having("near", near).having("far", far),
      reason: "Both shots should hold what was made of them",
    );
  });

  test("two people keep their shots while one of them renames a shot", () {
    final renamed = ShotPath(_flight.from, [
      const ShotLeg(
        2,
        4,
        Shot.at(480, 270, height: 500, turn: 30, tilt: 55, lens: 40),
        name: "Beside the box",
        id: "near",
      ),
      ..._flight.legs.skip(1),
    ]);
    final theirs = PathKind(_room, renamed);
    Map<String, Object?> saved(KnobKind<PathEdits> kind, PathEdits edits) =>
        kind.save(edits) as Map<String, Object?>;
    final before = _flight.timed(
      const PathEdits(),
      0,
      const KnobSpan(2.5, 6.5),
    );
    final met = const PartsRule().meet(
      saved(_camera.kind, before),
      saved(_camera.kind, _flight.timed(before, 1, const KnobSpan(7, 10))),
      saved(theirs, renamed.timed(before, 0, const KnobSpan(3, 6))),
    );
    expect(met.ours, met.theirs, reason: "Nobody should have to choose");
    final both = theirs.load(met.ours);
    expect(
      [for (final leg in renamed.edited(both).legs) (leg.start, leg.length)],
      [(3.0, 3.0), (7.0, 3.0), (12.0, 2.0)],
      reason: "The renamed shot and the other one should both be moved",
    );
    expect(
      theirs.show(both),
      "Beside the box: Starts 1 s later, Lasts 1 s less; "
      "Far away: Starts 2 s later, Lasts 1 s less",
      reason: "Each shot should be called what the code calls it now",
    );
  });

  group("the shots two people moved", () {
    final kind = _camera.kind as PathKind;
    PathEdits timed(PathEdits from, int leg, double start, double end) =>
        _flight.timed(from, leg, KnobSpan(start, end));
    ({PathEdits ours, PathEdits theirs}) meet(
      PathEdits ours,
      PathEdits theirs, {
      PathEdits was = const PathEdits(),
    }) {
      final met = kind
          .ruleIn(null)
          .meet(kind.save(was), kind.save(ours), kind.save(theirs));
      return (ours: kind.load(met.ours), theirs: kind.load(met.theirs));
    }

    List<(double, double)> timesOf(PathEdits edits) => [
      for (final leg in _flight.edited(edits).legs) (leg.start, leg.length),
    ];
    const none = PathEdits();

    test("go on when each of them said, where both can", () {
      final met = meet(timed(none, 0, 4, 8), timed(none, 1, 5.5, 9));
      expect(met.ours, met.theirs, reason: "Nobody should have to choose");
      expect(timesOf(met.ours), [
        (4.0, 4.0),
        (5.5, 3.5),
        (12.0, 2.0),
      ], reason: "Both shots should be where they were put");
    });

    test("are a choice where the one would push the other", () {
      final ours = timed(none, 0, 4.5, 8.5);
      final theirs = timed(none, 1, 3, 7);
      final met = meet(ours, theirs);
      expect(met.ours, ours, reason: "This is what the one saw");
      expect(met.theirs, theirs, reason: "This is what the other saw");
      final turned = meet(theirs, ours);
      expect(
        (turned.ours, turned.theirs),
        (theirs, ours),
        reason: "It should not matter who was first",
      );
    });

    test("are a choice where one goes back to the code", () {
      final was = timed(none, 1, 8, 12);
      final met = meet(timed(was, 0, 7, 11), none, was: was);
      expect(
        [timesOf(met.ours), timesOf(met.theirs)],
        [
          [(7.0, 4.0), (8.0, 4.0), (12.0, 2.0)],
          [(2.0, 4.0), (5.0, 4.0), (12.0, 2.0)],
        ],
        reason: "The first shot cannot leave after one that is back at 5 s",
      );
    });

    test("keep what else was changed of any shot in both", () {
      LegEdit turned(PathEdits edits, String id, double turn) =>
          LegEdit.fromJson({...edits.of(id).toJson(), "turn": turn});
      final ours = timed(none, 0, 4.5, 8.5);
      final theirs = timed(none, 1, 3, 7);
      final met = meet(
        ours.having("late", turned(ours, "late", 5)),
        theirs.having("start", turned(theirs, "start", 7)),
      );
      for (final (edits, times) in [(met.ours, ours), (met.theirs, theirs)]) {
        expect(
          timesOf(edits),
          timesOf(times),
          reason: "Only the times are in question",
        );
        expect(
          (edits.of("late").turn, edits.of("start").turn),
          (5.0, 7.0),
          reason: "Shots that only look elsewhere are in nobody's way",
        );
      }
    });

    test("are only a choice in the shot both changed", () {
      final ours = timed(none, 0, 2.5, 6.5);
      final theirs = timed(timed(none, 0, 3, 7), 2, 13, 15);
      final met = meet(ours, theirs);
      expect(
        [timesOf(met.ours), timesOf(met.theirs)],
        [
          [(2.5, 4.0), (5.0, 4.0), (13.0, 2.0)],
          [(3.0, 4.0), (5.0, 4.0), (13.0, 2.0)],
        ],
        reason: "Nobody else moved the last shot",
      );
    });

    test("never go on when nobody asked for it, whatever the two did", () {
      final random = Random(7);
      final counts = <bool, int>{};
      for (var round = 0; round < 2000; round++) {
        PathEdits some(PathEdits from) {
          var edits = from;
          for (var at = random.nextInt(3); at >= 0; at--) {
            final start = random.nextInt(28) / 2;
            edits = random.nextInt(4) == 0
                ? none
                : timed(edits, random.nextInt(3), start, start + 2);
          }
          return edits;
        }

        final was = some(none);
        final (ours, theirs) = (some(was), some(was));
        final met = meet(ours, theirs, was: was);
        (counts[met.ours == met.theirs] =
            (counts[met.ours == met.theirs] ?? 0) + 1);
        for (final edits in [met.ours, met.theirs]) {
          for (final (at, time) in timesOf(edits).indexed) {
            expect(
              [timesOf(ours)[at], timesOf(theirs)[at]],
              contains(time),
              reason:
                  "Shot $at of $was, which became ${ours.byId} and "
                  "${theirs.byId}, goes on when one of them put it",
            );
          }
        }
      }
      expect(
        counts.values,
        everyElement(greaterThan(100)),
        reason: "Both should come up often: $counts",
      );
    });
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

  group("what was changed of a shot stays with it", () {
    const there = Shot.at(300, 270, height: 600);
    const near = Shot.at(480, 270, height: 500);
    final path = ShotPath(there, const [
      ShotLeg(1, 2, near, name: "Shore", id: "shore"),
      ShotLeg(4, .1, there, name: "Shore", id: "back"),
      ShotLeg(6, 2, near, name: "Pier", id: "pier"),
    ]);

    /// The edits after they were written to a file and read again.
    PathEdits reopened(PathEdits edits) => _camera.kind.load(
      jsonDecode(jsonEncode(_camera.kind.save(edits))) as Object,
    );
    List<(double, double)> timesOf(ShotPath path) => [
      for (final leg in path.legs) (leg.start, leg.length),
    ];

    test("also when another has the same name", () {
      final edits = reopened(
        path.timed(const PathEdits(), 0, const KnobSpan(2, 4)),
      );
      expect(
        timesOf(path.edited(edits)),
        [(2.0, 2.0), (4.0, .1), (6.0, 2.0)],
        reason:
            "Only the first of the two shots at the shore was moved, and "
            "a very short one keeps its length",
      );
    });

    test("when the code puts others around it and calls it something else", () {
      final edits = reopened(
        path.timed(const PathEdits(), 0, const KnobSpan(2, 4)),
      );
      final later = ShotPath(there, const [
        ShotLeg(0, 1, near, name: "New", id: "new"),
        ShotLeg(1, 2, near, name: "The beach", id: "shore"),
        ShotLeg(1.5, 3, there, name: "Also new", id: "also"),
      ]);
      expect(
        timesOf(later.edited(edits)),
        [(0.0, 1.0), (1.5, 2.0), (1.5, 3.0)],
        reason:
            "The shot should leave as late as it can without pushing one "
            "that nobody changed",
      );
    });

    test("and is kept without doing anything when the shot is gone", () {
      final edits = reopened(
        path.timed(const PathEdits(), 0, const KnobSpan(2, 4)),
      );
      final without = ShotPath(there, path.legs.sublist(1));
      expect(
        timesOf(without.edited(edits)),
        timesOf(without),
        reason: "Nothing else should take the change over",
      );
      expect(without.lostIn(edits), [
        "shore",
      ], reason: "Studio should be able to say so");
      final more = reopened(without.timed(edits, 1, const KnobSpan(7, 9)));
      expect(more.byId.keys, [
        "shore",
        "pier",
      ], reason: "Another change should not throw it away");
    });

    test("with what a later version of Presentor saved of it", () {
      const saved = {
        "near": {
          "turn": 20.0,
          "blur": {"amount": 3},
        },
      };
      final edits = _camera.kind.load(saved);
      expect(
        _camera.kind.save(_flight.timed(edits, 0, _flight.spanOf(0))),
        saved,
        reason: "What cannot be read here should not be lost here",
      );
    });

    test("so two shots cannot have one id", () {
      ShotPath declared(String first, String second) => ShotPath(there, [
        ShotLeg(1, 2, near, name: "Shore", id: first),
        ShotLeg(1, 2, near, name: "Pier", id: second),
      ]);
      for (final (first, second) in [("a", "a"), ("a", "start")]) {
        expect(
          () => declared(first, second),
          throwsA(
            isA<ArgumentError>().having(
              (error) => "$error",
              "message",
              allOf(contains('"Pier"'), contains("id")),
            ),
          ),
          reason: "$first and $second cannot be told apart",
        );
      }
      expect(declared("a", "b").ids, ["start", "a", "b"], reason: "These can");
    });

    test("so a path that can be changed has an id for every shot", () {
      final short = ShotPath(there, const [
        ShotLeg(1, 2, near, id: "shore"),
        ShotLeg(6, 2, near, name: "Pier"),
      ]);
      expect(
        short.at(20).resolve(_page, (_) => null).height,
        greaterThan(0),
        reason: "A path that nobody can change needs none",
      );
      for (final (what, change) in <(String, void Function())>[
        ("a setting", () => _room.pathKnob("short", short)),
        ("the changes of none", () => short.edited(const PathEdits())),
      ]) {
        expect(
          change,
          throwsA(
            isA<ArgumentError>().having(
              (error) => "$error",
              "message",
              allOf(contains('"Pier"'), contains("id")),
            ),
          ),
          reason: "$what would lose the changes of a shot that has no id",
        );
      }
    });

    test("so a change from before the ids belongs to no shot", () {
      final old = reopened(
        const PathEdits().having("at 6", const LegEdit(start: 1)),
      );
      expect(
        [timesOf(path.edited(old)), path.lostIn(old)],
        [
          timesOf(path),
          ["at 6"],
        ],
        reason: "Nobody knows which shot was meant, so a person chooses",
      );
    });

    test("whatever becomes of the list it was made from", () {
      final legs = [...path.legs];
      final made = ShotPath(there, legs);
      legs.add(legs.first);
      expect(
        made.ids,
        path.ids,
        reason: "The ids were only checked for the shots there were",
      );
    });
  });

  /// The field of the setting called [label].
  Finder fieldOf(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is KnobControl && widget.edit.label == label,
    ),
    matching: find.byType(TextField),
  );

  testWidgets("the settings say when a move could not have its time", (
    tester,
  ) async {
    final studio = await tester.stand(
      const _Flight(),
      settings: [_camera],
      saved: {
        _camera.name: const {
          "gone": {"turn": 20.0},
        },
      },
    );
    expect(
      tester
          .widget<KnobEntry<double>>(
            find.ancestor(
              of: fieldOf("Starts at"),
              matching: find.byType(KnobEntry<double>),
            ),
          )
          .edit
          .spoken,
      "Camera, Far away, Starts at",
      reason: "A text that is not saved should say of which shot it is",
    );
    Future<void> type(String label, String text) async {
      await tester.enterText(fieldOf(label), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.rest();
    }

    final late = find.textContaining("to keep the moves in order");
    final short = find.text("A move must last at least 0.2 s.");
    await type("Starts at", "7");
    await type("Lasts", "3");
    expect(
      [late.evaluate().length, short.evaluate().length],
      [0, 0],
      reason: "Both are as they were asked for",
    );
    await type("Lasts", "0.1");
    expect(short, findsOne, reason: "It should say why it is another time");
    expect(
      _flight.edited(_saved(studio)).spanOf(1),
      const KnobSpan(7, 7.2),
      reason: "The times should be those that are said",
    );
    await type("Lasts", "2");
    expect(short, findsNothing, reason: "That is what was asked for");
  });

  testWidgets("a move that goes past this moment still says where it went", (
    tester,
  ) async {
    final studio = await tester.stand(const _Flight(), settings: [_camera]);
    expect(find.text("Far away"), findsOne, reason: "It is the shot of now");
    await tester.enterText(fieldOf("Starts at"), "20");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.rest();
    expect(
      _flight.edited(_saved(studio)).spanOf(1).start,
      12,
      reason: "The next move begins there",
    );
    expect(find.text("Near the box"), findsOne, reason: "It is the shot now");
    expect(
      find.text("Far away: Starts at 12 s to keep the moves in order."),
      findsOne,
      reason: "The field it was typed in is gone, with what was asked for",
    );
    await tester.enterText(fieldOf("Starts at"), "3");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.rest();
    expect(
      find.textContaining("to keep the moves in order"),
      findsNothing,
      reason: "It was about the change before",
    );
  });

  testWidgets("the settings of a shot explain themselves", (tester) async {
    await tester.stand(const _Flight(), settings: [_camera]);
    for (final (label, help) in [
      ("Starts at", "When the move begins on this camera path."),
      ("Lasts", "How long the move takes."),
      ("Turn", "Look left or right."),
      ("Tilt", "Look up or down."),
      ("Lean", "Tip the picture to one side."),
      (
        "Distance",
        "How far ahead the camera looks. 1 × is the original distance.",
      ),
      ("Lens", "A larger angle shows a wider view."),
    ]) {
      final field = fieldOf(label);
      final before = tester.getRect(field);
      await tester.showKeyboard(field);
      await tester.rest();
      expect(find.text(help), findsOne, reason: "$label has the focus");
      expect(
        tester.getRect(field),
        before,
        reason: "Nothing should move for it",
      );
      expect(
        tester.getRect(find.text(help)).overlaps(before),
        isFalse,
        reason: "What is typed should stay in sight",
      );
    }
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.rest();
    await tester.pump(300.ms);
    expect(
      find.text("A larger angle shows a wider view."),
      findsNothing,
      reason: "Nobody is at the field any more",
    );
  });

  testWidgets("the settings tell of changes that belong to no shot", (
    tester,
  ) async {
    final studio = await tester.stand(
      const _Flight(),
      settings: [_camera],
      saved: {
        _camera.name: const {
          "gone": {"turn": 20.0},
        },
      },
    );
    expect(
      find.text(
        "This shot is missing from the camera path. Your edits are saved but "
        "have no effect. Use the reset arrow to remove them.",
      ),
      findsOneWidget,
      reason: "Someone has to know that a change of theirs does nothing",
    );
    await tester.pull("Closer or farther", const Offset(0, -60));
    expect(
      _saved(studio).byId.keys,
      containsAll(["gone", "far"]),
      reason: "Only a person may throw it away",
    );
    final back = find.byIcon(Icons.undo_rounded);
    await tester.tap(back.last, warnIfMissed: false);
    await tester.pump();
    expect(_saved(studio).byId.keys, [
      "far",
    ], reason: "The way back next to it should do that");
  });

  testWidgets("what is in the middle goes along with a drag", (tester) async {
    final studio = await tester.stand(const _Flight(), stage: 0);
    for (final tool in ["Look around", "Move camera"]) {
      final before = tester.space.sight;
      final middle = before.middle;
      const by = Offset(60, -30);
      await tester.pull(tool, by);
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
    await tester.pull("Closer or farther", const Offset(0, -60));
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
    await tester.pull("Move around subject", const Offset(80, 0));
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
    final start = tester.getCenter(
      find.descendant(
        of: find.descendant(
          of: find.byType(PathMap),
          matching: gripOf("Move camera"),
        ),
        matching: find.byType(CustomPaint),
      ),
    );
    await tester.dragFrom(start, const Offset(20, 0));
    await tester.rest();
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

    await tester.pull("Turn camera", const Offset(25, 10));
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
