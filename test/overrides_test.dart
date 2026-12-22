import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

final _lift = Knob.duration("lift", 400.ms);
final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "_Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("liftoff", (ref) sync* {
      yield* ref.waitFor(ref.read(_lift));
      yield* ref.beat(
        "climb",
        1.seconds,
        (time) => _height(1.0, time),
        marks: {"top": 0.5},
      );
    });
    yield* ref.stage("orbit", (ref) sync* {});
  }
}

Overrides _overrides() => Overrides({
  StudioSetting.knob.on("lift"): 200,
  StudioSetting.length.on("_Launch/liftoff/climb"): 600.ms,
  StudioSetting.hold.on("_Launch/liftoff"): 2.seconds,
});

void main() {
  setUp(Playthrough.forgetShared);

  final overrides = _overrides();

  test("one value sets the knobs and the times of a deck", () {
    final [liftoff, orbit] = Playthrough([
      const _Launch(),
    ], overrides: overrides).steps(0);
    expect(
      liftoff.beats.single.start,
      200.ms,
      reason: "The knob sets how long the stage waits before its beat",
    );
    expect(
      liftoff.beats.single.length,
      600.ms,
      reason: "The beat lasts as long as the overrides say",
    );
    expect(
      orbit.start,
      Animator.onFrame(2.seconds),
      reason: "The stage is held as long as the overrides say",
    );
  });

  test("equal overrides share one play of the deck", () {
    const slides = [_Launch()];
    final again = _overrides();
    expect(
      again,
      isNot(same(overrides)),
      reason: "The second value is made apart from the first",
    );
    expect(
      Playthrough.shared(slides, overrides: overrides),
      same(Playthrough.shared(slides, overrides: again)),
      reason: "Overrides are compared by value",
    );
    expect(
      Playthrough.shared(slides, overrides: overrides),
      isNot(same(Playthrough.shared(slides))),
      reason: "Other overrides play the deck again",
    );
  });

  test("merging overrides lets the later entries win", () {
    final merged = overrides.merge(
      Overrides({
        StudioSetting.knob.on("lift"): 300,
        StudioSetting.at.on("_Launch/liftoff/climb@top"): 300.ms,
      }),
    );
    expect(
      merged,
      Overrides({
        StudioSetting.knob.on("lift"): 300,
        StudioSetting.length.on("_Launch/liftoff/climb"): 600.ms,
        StudioSetting.at.on("_Launch/liftoff/climb@top"): 300.ms,
        StudioSetting.hold.on("_Launch/liftoff"): 2.seconds,
      }),
      reason: "Every setting merges by its cell",
    );
    expect(Overrides.none.isEmpty, isTrue, reason: "No entries override");
  });

  test("overrides keep a copy of the cells they are given", () {
    final cells = <StudioCell, Object>{
      StudioSetting.knob.on("lift"): 200,
      StudioSetting.hold.on("_Launch/liftoff"): 2.seconds,
    };
    final made = Overrides(cells);
    final hash = made.hashCode;
    cells[StudioSetting.knob.on("lift")] = 300;
    cells[StudioSetting.hold.on("_Launch/orbit")] = 1.seconds;
    expect(made.cells, {
      StudioSetting.knob.on("lift"): 200,
      StudioSetting.hold.on("_Launch/liftoff"): 2.seconds,
    }, reason: "A change to the caller's map does not reach the overrides");
    expect(
      made.hashCode,
      hash,
      reason: "The overrides keep the hash they were made with",
    );
    expect(
      () => made.cells[StudioSetting.length.on("_Launch/liftoff/climb")] =
          1.seconds,
      throwsUnsupportedError,
      reason: "The cells of the overrides cannot be changed",
    );
  });

  test("a deck plays its studio layer over its own overrides", () {
    final studio = StudioLayer(
      Overrides({StudioSetting.hold.on("_Launch/liftoff"): 5.seconds}),
      const [],
    );
    final deck = Deck(
      title: "Launch",
      slides: const [_Launch()],
      overrides: overrides,
    ).withStudio(studio);
    expect(
      deck.overrides,
      overrides,
      reason: "The studio layer leaves the code's overrides apart",
    );
    expect(
      deck.playedOverrides.valueOf<Duration>(
        StudioSetting.hold,
        "_Launch/liftoff",
      ),
      5.seconds,
      reason: "The studio's hold wins over the code's",
    );
    expect(
      deck.playedOverrides.valueOf<Duration>(
        StudioSetting.length,
        "_Launch/liftoff/climb",
      ),
      600.ms,
      reason: "What the studio does not set keeps the code's value",
    );
    expect(
      deck.copyWith(autoplay: const Autoplay()).studio,
      studio,
      reason: "A copy keeps its studio layer",
    );
    expect(
      deck.withStudio(StudioLayer.none).playedOverrides,
      overrides,
      reason: "A new studio layer replaces the old one, never merges",
    );
  });

  test("a deck carries its overrides to every slide it builds", () {
    final deck = Deck(
      title: "Launch",
      slides: const [_Launch()],
    ).copyWith(overrides: overrides);
    expect(
      deck.overrides,
      overrides,
      reason: "A copy of a deck takes the overrides it is given",
    );
    expect(
      deck.copyWith(autoplay: const Autoplay()).overrides,
      overrides,
      reason: "A copy keeps what it is not given",
    );
  });

  group("overrides given for one view merge over the deck's", () {
    final deck = Deck(
      title: "Launch",
      slides: const [_Launch()],
      overrides: overrides,
    );
    final knob = Overrides({StudioSetting.knob.on("lift"): 100});

    testWidgets("a take keeps the deck's times when it sets a knob", (
      tester,
    ) async {
      final take = await tester.take(deck, 0, overrides: knob);
      expect(
        take.overrides,
        overrides.merge(knob),
        reason: "The knob of the take joins the overrides of the deck",
      );
      expect(
        take.script.first.hold,
        2.seconds,
        reason: "The take keeps the deck's hold of the first stage",
      );
      expect(
        take.script.first.beats.single.start,
        100.ms,
        reason: "The take plays with its own knob",
      );
    });

    testWidgets("a slide built with a knob keeps the deck's times", (
      tester,
    ) async {
      await tester.pumpWidget(
        deck.still(0, brightness: Brightness.light, overrides: knob),
      );
      final still = tester.widget<SlideAtStage>(find.byType(SlideAtStage));
      expect(
        still.overrides,
        overrides.merge(knob),
        reason: "The slide plays with the deck's overrides and the knob",
      );
    });
  });

  group("keys the overrides name that no play reaches", () {
    test("a misspelled hold is reported", () {
      final play = Playthrough(
        const [_Launch()],
        overrides: Overrides({
          StudioSetting.hold.on("_Launch/lifoff"): 2.seconds,
          StudioSetting.hold.on("_Launch/orbit"): 1.seconds,
        }),
      );
      final unreached = play.overrides.unreachedIn(play);
      expect(unreached.keysOf(StudioSetting.hold), [
        "_Launch/lifoff",
      ], reason: "No stage of the deck has the misspelled key");
      expect(
        unreached.isEmpty,
        isFalse,
        reason: "A key no play reaches is something to report",
      );
      expect(
        unreached.describe().join("\n"),
        contains("_Launch/lifoff"),
        reason: "The report names the key",
      );
    });

    test("beats, marks and knobs no play reaches are reported", () {
      final play = Playthrough(
        const [_Launch()],
        overrides: Overrides({
          StudioSetting.knob.on("lift"): 100,
          StudioSetting.knob.on("lfit"): 100,
          StudioSetting.length.on("_Launch/liftoff/climb"): 1.seconds,
          StudioSetting.length.on("_Launch/orbit/x"): 1.seconds,
          StudioSetting.at.on("_Launch/liftoff/climb@top"): 300.ms,
          StudioSetting.at.on("_Launch/liftoff/climb@bottom"): 300.ms,
        }),
      );
      final unreached = play.overrides.unreachedIn(play, knobsRead: {"lift"});
      expect(unreached.keysOf(StudioSetting.length), [
        "_Launch/orbit/x",
      ], reason: "No such beat");
      expect(unreached.keysOf(StudioSetting.at), [
        "_Launch/liftoff/climb@bottom",
      ], reason: "The beat has no such mark");
      expect(unreached.keysOf(StudioSetting.knob), [
        "lfit",
      ], reason: "No slide read that knob");
      expect(
        play.overrides.unreachedIn(play).keysOf(StudioSetting.knob),
        isEmpty,
        reason: "Without the knobs read, knobs are not checked",
      );
    });

    test("overrides the play reaches report nothing", () {
      final play = Playthrough(const [_Launch()], overrides: overrides);
      expect(
        play.overrides.unreachedIn(play, knobsRead: {"lift"}).isEmpty,
        isTrue,
        reason: "Every key of the overrides is reached",
      );
    });
  });

  group("the waits of the studio", () {
    final studio = StudioLayer(
      Overrides({
        StudioSetting.wait.on("_Launch/liftoff/climb"): 3.seconds,
        StudioSetting.length.on("_Launch/liftoff/climb"): 600.ms,
      }),
      const [],
    );
    const deck = Deck(title: "Launch", slides: [_Launch()]);

    Future<double> heightAfterPlay(WidgetTester tester, Deck deck) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) =>
                deck.build(context, start: PresentationPosition.start),
          ),
        ),
      );
      final below = tester.element(find.byType(PresentationView));
      await tester.pump();
      for (var frame = 0; frame < 90; frame++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      return Presentation.signalsOf(below, listen: false).read(_height);
    }

    testWidgets("do not hold up a press of the presenter", (tester) async {
      expect(
        await heightAfterPlay(tester, deck.withStudio(studio)),
        1.0,
        reason: "The beat should play at once, not 3 s after the press",
      );
    });

    testWidgets("play in a deck that paces itself", (tester) async {
      final playing = deck.copyWith(autoplay: const Autoplay());
      expect(
        await heightAfterPlay(tester, playing.withStudio(studio)),
        0.0,
        reason: "The beat should still wait for the voice after 1.5 s",
      );
      await tester.pumpWidget(const SizedBox());
    });

    test("leave the studio's lengths and the code's waits alone", () {
      final code = Overrides({
        StudioSetting.wait.on("_Launch/liftoff/climb"): 1.seconds,
      });
      final live = deck
          .copyWith(overrides: code)
          .withStudio(studio)
          .presentedOverrides;
      expect(
        live.valueOf<Duration>(StudioSetting.wait, "_Launch/liftoff/climb"),
        1.seconds,
        reason: "The wait the deck itself sets should stay",
      );
      expect(
        live.valueOf<Duration>(StudioSetting.length, "_Launch/liftoff/climb"),
        600.ms,
        reason: "The studio's length should play live too",
      );
    });
  });
}
