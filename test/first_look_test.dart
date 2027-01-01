import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _door = Signal.constant(0.0, debugLabel: "door");
final _half = Signal.derived(
  (signals) => signals.read(_door) / 2,
  initialValue: 0.0,
  debugLabel: "half",
);
final _votes = Signal.constant(0, debugLabel: "votes");
final _wide = Knob.number("wide", 3);

class _Door extends Slide {
  const _Door(this.id);

  @override
  final String id;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("opens", (ref) {
      ref.read(_half);
      return [_door.flow(100, 2.seconds)];
    });
    yield ref.stage("closes", (ref) => [_door.flow(0, 2.seconds)]);
  }
}

Presentor _open({
  PresentationPosition at = PresentationPosition.start,
  Overrides overrides = Overrides.none,
}) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: const [_Door("front"), _Door("back")],
  );
  addTearDown(presentor.dispose);
  if (at != PresentationPosition.start) {
    presentor.jumpTo(at, time: Duration.zero);
  }
  return presentor..tick(Duration.zero);
}

FirstLook? _look(Presentor presentor, [Map<String, Object?> made = const {}]) =>
    FirstLook.of(presentor, "room", made);

void main() {
  setUp(Playthrough.forgetShared);

  test("a talk that opens twice looks the same", () {
    final look = _look(_open());
    expect(look, isNotNull, reason: "Nothing happened yet");
    expect(_look(_open()), look, reason: "It opens as it did before");
  });

  test("each stage of each slide has a look of its own", () {
    final looks = {
      for (final at in const [
        PresentationPosition.start,
        PresentationPosition(0, 1),
        PresentationPosition(1),
      ])
        _look(_open(at: at)),
    };
    expect(looks, hasLength(3), reason: "They show other moments");
    expect(looks, isNot(contains(null)), reason: "All can be opened at");
  });

  test("a talk that opens at the end of a stage has the look of that", () {
    const at = PresentationPosition(1);
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_Door("front"), _Door("back")],
      start: at,
    )..tick(Duration.zero);
    addTearDown(presentor.dispose);
    final look = _look(presentor);
    expect(look, isNotNull, reason: "The presenter may open it there again");
    expect(look, _look(_open()..jumpTo(at)), reason: "A jump shows the same");
    expect(
      look,
      isNot(_look(_open(at: at))),
      reason: "The door is open then, and not as the slide begins",
    );
  });

  test("a move on the way has no look", () {
    final presentor = _open()..tick(500.ms);
    expect(_look(presentor), isNull, reason: "The door has begun to open");
  });

  test("what the audience changed has no look", () {
    final presentor = _open();
    presentor.signals.read(_votes);
    expect(_look(presentor), isNotNull, reason: "Reading changes nothing");
    presentor.scripts.play(_votes.set(3));
    expect(_look(presentor), isNull, reason: "The next show has no votes");
  });

  test("a value of Studio changes the look", () {
    final edited = Overrides({StudioSetting.knob.on(_wide.name): 5.0});
    expect(
      _look(_open(overrides: edited)),
      isNot(_look(_open())),
      reason: "The picture was made with another value",
    );
    final later = Overrides({StudioSetting.hold.on("front/opens"): 6.seconds});
    expect(
      _look(_open(overrides: later)),
      _look(_open()),
      reason: "How long a stage lasts does not show when it begins",
    );
  });

  test("what the drawing says it is made with changes the look", () {
    expect(
      _look(_open(), {"size": 1}),
      isNot(_look(_open(), {"size": 2})),
      reason: "A picture of another size does not fit",
    );
  });
}
