import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:vector_math/vector_math.dart" show Vector3;

final _room = Space("room");
final _box = Solid(
  "box",
  const Spot(480, 270),
  (read) => const Shape.box(200, 120, 60, surface: Surface(Color(0xff2f6fb0))),
  space: _room,
  parts: [_lid],
);
final _lid = Solid(
  "lid",
  const Spot(0, 0, z: 60),
  (read) => const Shape.box(80, 60, 10, surface: Surface(Color(0xffb0502f))),
);

final _place = _box.spotKnob("place", const Spot(420, 300, z: 20, turn: 10));
final _lidPlace = _lid.spotKnob("lidPlace", const Spot(30, 10, z: 60));
final _shot = _room.shotKnob(
  "shot",
  const Shot.at(480, 270, height: 700, turn: 25, tilt: 50),
);
final _light = _room.lightKnob("light", const Light(turn: -40));

class _Slide extends Slide {
  const _Slide();

  @override
  String get id => "slide";

  @override
  bool get hasFooter => false;

  @override
  List<StudioControl> get controls => [_place, _lidPlace, _shot, _light];

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("flat", (ref) sync* {
      yield [_room.fadeIn(duration: 0.ms), _box.fadeIn(duration: 0.ms)].all();
    });
    yield ref.stage("deep", (ref) sync* {
      yield [
        _room.look(ref.read(_shot), 1.seconds),
        _room.shine(ref.read(_light), 1.seconds),
        _box.to(ref.read(_place), 1.seconds),
        _lid.to(ref.read(_lidPlace), 1.seconds),
      ].all();
    });
  }
}

/// The slide with its handles, changed as Studio does it.
class _Studio extends StatefulWidget {
  const _Studio({this.stage = 1, this.saved = const {}});

  final int stage;
  final Map<String, Object> saved;

  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  static final _deck = Deck(
    title: "Studio",
    designSize: const Size(960, 540),
    credit: false,
    slides: const [_Slide()],
  );

  late final saved = {...widget.saved};
  int kept = 0;

  Overrides get _overrides => Overrides({
    for (final MapEntry(key: name, :value) in saved.entries)
      StudioSetting.knob.on(name): value,
  });

  KnobValues _values(Knob<Object> knob) =>
      KnobValues.saved([knob], (knob) => saved[knob.name]);

  T read<T extends Object>(Knob<T> knob) => _values(knob).read(knob);

  @override
  Widget build(BuildContext context) => LiveMode(
    enabled: false,
    child: _deck.buildSlide(
      context,
      0,
      stage: widget.stage,
      overrides: _overrides,
      overlay: KnobHandles(
        controls: {
          for (final knob in const _Slide().controls.cast<Knob<Object>>())
            knob: KnobEdit(
              label: knob.label,
              value: () => _values(knob),
              original: KnobValues.new,
              onChange: (next) =>
                  setState(() => saved[knob.name] = next.savedOf(knob)),
              onDone: () => kept++,
              onCancel: () {},
            ),
        },
      ),
    ),
  );
}

Finder _grip(String spoken) => find.byWidgetPredicate(
  (widget) => widget is KnobGrip && widget.edit.spoken == spoken,
  description: "the grip $spoken",
);

Finder _dotOf(String spoken) =>
    find.descendant(of: _grip(spoken), matching: find.byType(CustomPaint));

extension on WidgetTester {
  Future<_StudioState> open({
    int stage = 1,
    Map<String, Object> saved = const {},
  }) async {
    view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await runAsync(() async {
      await Engine.load();
      await pumpWidget(
        MaterialApp(
          home: _Studio(stage: stage, saved: saved),
        ),
      );
    });
    await rest();
    return state(find.byType(_Studio));
  }

  /// Lets the handles follow the slide.
  Future<void> rest() async {
    for (var frame = 0; frame < 4; frame++) {
      await pump(16.ms);
    }
  }

  Offset dot(String spoken) => getCenter(_dotOf(spoken));

  Future<void> pull(String spoken, Offset by) async {
    await dragFrom(dot(spoken), by);
    await rest();
  }

  RenderSpace get space =>
      RenderSpace.of(renderObject(find.byType(KnobHandles)).parent!)!;
}

Matcher _nearTo(Offset at, [double distance = 1.5]) =>
    within<Offset>(distance: distance, from: at);

void main() {
  testWidgets("a solid stays under the pointer that drags it over the page", (
    tester,
  ) async {
    final studio = await tester.open();
    for (final (name, knob) in [("Place", _place), ("Lid place", _lidPlace)]) {
      final before = studio.read(knob);
      final start = tester.dot(name);
      const by = Offset(60, -35);
      await tester.pull(name, by);
      final now = studio.read(knob);
      expect(
        tester.dot(name),
        _nearTo(start + by),
        reason: "$name should be where the pointer let it go",
      );
      expect(
        (now.z, now.turn, now.tilt),
        (before.z, before.turn, before.tilt),
        reason: "$name should slide over what it stands on",
      );
      expect(now, isNot(before), reason: "$name should have moved");
    }
    expect(studio.kept, 2, reason: "each drag is one step to undo");
  });

  testWidgets("the press that chooses a solid can go on as a drag", (
    tester,
  ) async {
    final studio = await tester.open();
    final before = studio.read(_place);
    final start = tester.dot("Place");
    final gesture = await tester.startGesture(start);
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(10, 5));
      await tester.pump(16.ms);
    }
    await gesture.up();
    await tester.rest();
    expect(
      tester.dot("Place"),
      _nearTo(start + const Offset(60, 30)),
      reason: "what was pressed is what moves",
    );
    expect(
      studio.read(_place).turn,
      before.turn,
      reason: "what shows up on the press should not take over the drag",
    );
  });

  testWidgets("a chosen solid is dragged up and around", (tester) async {
    final studio = await tester.open();
    expect(
      _grip("Place, Height"),
      findsNothing,
      reason: "a solid that is not chosen should show no more than a ring",
    );
    await tester.tapAt(tester.dot("Place"));
    await tester.rest();

    final before = studio.read(_place);
    final high = tester.dot("Place, Height");
    await tester.pull("Place, Height", const Offset(0, -40));
    final lifted = studio.read(_place);
    expect(lifted.z, greaterThan(before.z), reason: "up should lift it");
    expect(
      lifted,
      before.copyWith(z: lifted.z),
      reason: "only its height should change",
    );
    expect(
      tester.dot("Place, Height"),
      _nearTo(high + const Offset(0, -40), 3),
      reason: "the grip should stay under the pointer",
    );

    final side = tester.dot("Place, Turn");
    final middle = tester.dot("Place");
    await tester.dragFrom(side, middle + (middle - side) * .9 - side);
    await tester.rest();
    final turned = studio.read(_place);
    expect(
      (turned.turn - lifted.turn).abs(),
      closeTo(180, 40),
      reason: "to the other side is half a round",
    );
    expect(
      turned,
      lifted.copyWith(turn: turned.turn),
      reason: "only its turn should change",
    );

    await tester.tapAt(const Offset(5, 5));
    await tester.rest();
    expect(
      _grip("Place, Height"),
      findsNothing,
      reason: "a click elsewhere should let go of it",
    );
  });

  testWidgets("seen from above a solid is lifted by dragging up", (
    tester,
  ) async {
    final above = {"shot": _shot.kind.save(_shot.fallback.orbited(-25, -50)!)};
    final studio = await tester.open(saved: above);
    await tester.tapAt(tester.dot("Place"));
    await tester.rest();
    final before = studio.read(_place);
    await tester.pull("Place, Height", const Offset(0, -54));
    expect(
      studio.read(_place),
      before.copyWith(z: before.z + 70),
      reason: "54 of the 540 on the screen are 70 of the 700 in the picture",
    );
  });

  testWidgets("the camera turns, comes closer and aims", (tester) async {
    final studio = await tester.open();
    Map<String, double> now() => {
      for (final MapEntry(:key, :value)
          in (_shot.kind.save(studio.read(_shot)) as Map).entries)
        key as String: value as double,
    };
    final before = now();
    await tester.pull("Shot", const Offset(-50, 30));
    final turned = now();
    expect(
      (turned["turn"]!, turned["tilt"]!),
      (before["turn"]! + 15, before["tilt"]! - 9),
      reason: "the room should turn along with the pointer",
    );
    await tester.pull("Shot, Closer", const Offset(0, -80));
    expect(
      now()["height"],
      lessThan(turned["height"]!),
      reason: "up should bring the camera closer",
    );
    const by = Offset(70, 25);
    await tester.pull("Shot, Looks at", by);
    final aimed = now();
    expect(
      tester.dot("Shot, Looks at"),
      _nearTo(const Offset(480, 270)),
      reason: "what the camera looks at is in the middle again",
    );
    expect(
      (aimed["turn"], aimed["tilt"], aimed["z"]),
      (turned["turn"], turned["tilt"], 0),
      reason: "aiming should not turn the camera",
    );
    expect(
      tester.space.sight.middle.x,
      closeTo(aimed["x"]! / 100, 1e-6),
      reason: "the picture should follow",
    );
  });

  testWidgets("the sun comes from where it is dragged to", (tester) async {
    final studio = await tester.open();
    const by = Offset(120, 60);
    final start = tester.dot("Light");
    await tester.pull("Light", by);
    expect(
      tester.dot("Light"),
      _nearTo(start + by, 1),
      reason: "the sun should be where the pointer let it go",
    );
    final light = studio.read(_light);
    await tester.pull("Light", const Offset(480, 500) - tester.dot("Light"));
    expect(
      studio.read(_light).turn,
      closeTo(25, .5),
      reason: "below the middle is the side the camera is on",
    );
    expect(
      studio.read(_light).sun,
      light.sun,
      reason: "dragging should not change how strong it is",
    );
  });

  testWidgets("only what the stage ends with has a handle", (tester) async {
    await tester.open(stage: 0);
    expect(
      find.byType(KnobGrip<Spot>),
      findsNothing,
      reason: "the box does not stand at its place yet",
    );
    expect(
      find.byType(KnobGrip<Shot>),
      findsNothing,
      reason: "the camera still looks at the page",
    );
  });

  test("every shot is saved with its numbers", () {
    for (final shot in [
      const Shot.page(),
      const Shot.page(part: Rect.fromLTWH(10, 20, 300, 200)),
      Shot.of(_box, turn: 20, tilt: 40, fill: .7),
      const Shot.at(10, 20, height: 300, z: 5, turn: 200),
      const Shot.from((1, 2, 300), to: (4, 5, 6), lens: 40),
    ]) {
      final knob = _room.shotKnob("any", shot);
      expect(
        knob.kind.load(knob.kind.save(shot)),
        shot,
        reason: "$shot should come back as it was",
      );
    }
    final knob = _room.shotKnob("any", Shot.of(_box, turn: 20));
    expect(
      knob.problemOf(_shot.kind.save(_shot.fallback)),
      isNotNull,
      reason: "the numbers of another kind of shot do not fit",
    );
  });

  test("a camera at an exact point goes around what it looks at", () {
    const shot = Shot.from((0, 300, 400), to: (0, 0, 0));
    final sight = shot.resolve(const Size(960, 540), (_) => null);
    final turned = shot
        .orbited(90, 0)!
        .resolve(const Size(960, 540), (_) => null);
    expect(
      turned.turn - sight.turn,
      closeTo(90, 1e-6),
      reason: "it should be a quarter further",
    );
    expect(
      turned.tilt,
      closeTo(sight.tilt, 1e-6),
      reason: "it should stay as high",
    );
    expect(
      turned.distance,
      closeTo(sight.distance, 1e-6),
      reason: "it should stay as far",
    );
    expect(
      sight.meet(
        sight.project(Vector3(1, 0, 2), const Size(960, 540))!.$1,
        const Size(960, 540),
        through: Vector3.zero(),
        facing: Vector3(0, 1, 0),
      ),
      isA<Vector3>()
          .having((it) => it.x, "x", closeTo(1, 1e-6))
          .having((it) => it.z, "z", closeTo(2, 1e-6)),
      reason: "a point of the page is found again where it is seen",
    );
  });
}
