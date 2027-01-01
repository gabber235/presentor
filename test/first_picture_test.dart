import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

final _door = Signal.constant(0.0, debugLabel: "door");
final _votes = Signal.constant(0, debugLabel: "votes");
final _poster = Signal<String?>.constant(null, debugLabel: "poster");
final _wide = Knob.number("wide", 3);

/// What takes its time, as far as the talk knows.
class _Scene extends BoxActor {
  _Scene() : super("scene", Place.fill, _nothing);

  static Widget _nothing(BuildContext context) => const SizedBox();

  @override
  bool get takesTime => true;
}

final _scene = _Scene();
final _other = _Scene();

class _Room extends Slide {
  const _Room(this.id, this.scenes);

  @override
  final String id;
  final List<_Scene> scenes;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "opens",
      (ref) => [
        [for (final scene in scenes) scene.enter()].all(),
        _door.flow(100, 2.seconds),
      ],
    );
    yield ref.stage("closes", (ref) => [_door.flow(0, 2.seconds)]);
  }
}

class _Kept extends Fake implements FirstPicture {}

class _Extra extends PresentationExtension {
  const _Extra();

  @override
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  }) => child;
}

Presentor _open({
  List<_Scene>? scenes,
  PresentationPosition start = PresentationPosition.start,
  Overrides overrides = Overrides.none,
}) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: [
      _Room("front", scenes ?? [_scene]),
      _Room("back", [_other]),
    ],
    start: start,
  );
  addTearDown(presentor.dispose);
  return presentor..tick(Duration.zero);
}

void main() {
  setUp(Playthrough.forgetShared);

  group("a talk opens with", () {
    test("the one scene of its first moment", () {
      expect(_open().opensWith, _scene, reason: "Nothing happened yet");
    });

    test("nothing of the kind when there are two or none", () {
      expect(
        _open(scenes: [_scene, _other]).opensWith,
        isNull,
        reason: "A picture of one might be shown for the other",
      );
      expect(_open(scenes: []).opensWith, isNull, reason: "All is there");
    });

    test("nothing of the kind anywhere else", () {
      for (final at in const [
        PresentationPosition(0, 1),
        PresentationPosition(1),
      ]) {
        expect(_open(start: at).opensWith, isNull, reason: "It opens at $at");
        final came = _open()..jumpTo(at, time: Duration.zero);
        expect(came.opensWith, isNull, reason: "The presenter went to $at");
        came.jumpTo(PresentationPosition.start, time: Duration.zero);
        expect(came.opensWith, isNull, reason: "Coming back is not opening");
      }
    });

    test("nothing of the kind once anything in it has changed", () {
      expect(
        (_open()..tick(500.ms)).opensWith,
        isNull,
        reason: "The door has begun to open",
      );
      final presentor = _open();
      presentor.signals.read(_votes);
      expect(presentor.opensWith, _scene, reason: "Reading changes nothing");
      presentor.signals.set(_votes, 3);
      expect(presentor.opensWith, isNull, reason: "The next show has no votes");
      final empty = _open()..signals.set(_poster, "up");
      expect(empty.opensWith, isNull, reason: "There was no poster");
    });
  });

  group("what it looks like", () {
    String lookOf(
      Overrides overrides, [
      Map<String, Object?> made = const {},
    ]) => FirstPicture.lookOf(_open(overrides: overrides), made);

    test("is the same when it opens twice", () {
      final wide = StudioSetting.knob.on(_wide.name);
      final hold = StudioSetting.hold.on("front/opens");
      expect(
        lookOf(Overrides({wide: 5.0, hold: 6.seconds})),
        lookOf(Overrides({hold: 6.seconds, wide: 5.0})),
        reason: "In which order Studio stored them shows nowhere",
      );
    });

    test("is another with other values or another size", () {
      final plain = lookOf(Overrides.none);
      expect(
        lookOf(Overrides({StudioSetting.knob.on(_wide.name): 5.0})),
        isNot(plain),
        reason: "Studio changed a value",
      );
      expect(
        lookOf(Overrides.none, {"size": 1}),
        isNot(lookOf(Overrides.none, {"size": 2})),
        reason: "A picture of another size does not fit",
      );
      final still = _open()..reducesMotion = true;
      expect(
        FirstPicture.lookOf(still, const {}),
        isNot(plain),
        reason: "Moves show their end from their start on",
      );
    });
  });

  testWidgets("a talk that opens in a way of its own is kept from a picture", (
    tester,
  ) async {
    final kept = _Kept();
    final deck = Deck(
      title: "Talk",
      slides: const [_Room("front", [])],
      builder: (context, child) => child,
    );
    Future<Element> open(Widget Function(Widget talk) around) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(home: around(Builder(builder: deck.build))),
      );
      return tester.element(find.byType(Presentation));
    }

    final plain = await open((talk) => talk);
    expect(
      plain.findAncestorWidgetOfExactType<FirstPictureScope>(),
      isNull,
      reason: "Without a picture there is nothing to keep it from",
    );
    final masked = await open((talk) => FirstPictureScope(kept, child: talk));
    expect(
      FirstPicture.maybeOf(masked),
      isNull,
      reason: "It may show anything around the slides",
    );
  });

  test("only a talk that shows nothing of its own opens alike", () {
    final slides = [
      _Room("front", [_scene]),
    ];
    Deck deck({
      bool secrets = false,
      List<PresentationExtension> extensions = const [],
      DeckBuilder? builder,
    }) => Deck(
      title: "Talk",
      slides: slides,
      secrets: secrets,
      extensions: extensions,
      builder: builder,
    );
    expect(deck().opensAlike, isTrue, reason: "Its slides decide everything");
    expect(
      deck(secrets: true).opensAlike,
      isFalse,
      reason: "An answer that was shown would be given away the next time",
    );
    expect(
      deck(extensions: const [_Extra()]).opensAlike,
      isFalse,
      reason: "It may show the scores of an earlier time",
    );
    expect(
      deck(builder: (context, child) => child).opensAlike,
      isFalse,
      reason: "It may show anything around the slides",
    );
  });
}
