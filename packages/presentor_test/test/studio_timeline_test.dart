import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Scripted extends Slide {
  const _Scripted(this.id, this.script);

  @override
  final String id;

  final AnimationGenerator script;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

class _Still extends Slide {
  const _Still();

  @override
  String get id => "still";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => const [];
}

final _slides = <Slide>[
  _Scripted("Launch", (ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat(
        "rise",
        1.seconds,
        (time) => _height(1.0, time),
        marks: {"top": 0.5},
      );
    });
    yield* ref.stage("orbit", (ref) sync* {
      yield* ref.beat("drift", 500.ms, (time) => _height(2.0, time));
    });
  }),
  const _Still(),
];

void main() {
  setUp(Playthrough.forgetShared);

  StudioTimeline timeline(Overrides studio, {Overrides code = Overrides.none}) {
    final deck = Deck(
      title: "Launch",
      slides: _slides,
      overrides: code,
    ).withStudio(studio);
    return StudioTimeline.of(
      Playthrough(
        deck.slides,
        overrides: deck.playedOverrides,
        pacing: StagePacing.afterRest(1.seconds),
      ),
      studio: deck.studio,
    );
  }

  test("studio show lists stages beats and marks with times and sources", () {
    final json = timeline(
      Overrides({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.length.on("Launch/intro/rise"): 2.seconds,
      }),
      code: Overrides({
        StudioSetting.at.on("Launch/orbit/drift@x"): 1.ms,
        StudioSetting.hold.on("still"): 3.seconds,
      }),
    ).json;
    final slides = (json["slides"]! as List).cast<Map<String, Object?>>();
    final stages = (slides.first["stages"]! as List)
        .cast<Map<String, Object?>>();

    expect(stages.map((stage) => stage["key"]), [
      "Launch/intro",
      "Launch/orbit",
    ], reason: "each stage should be listed by its key");
    expect(
      stages.first,
      containsPair("holdMs", 6000),
      reason: "the studio hold should be the stage's hold",
    );
    expect(
      (
        stages.first["startMs"],
        stages.first["lengthMs"],
        stages.first["holdFrom"],
      ),
      (0, 6000, "studio"),
      reason: "the first stage starts at 0 and lasts its studio hold",
    );
    expect(
      (stages.last["startMs"], stages.last["holdMs"], stages.last["holdFrom"]),
      (6000, null, null),
      reason: "the next stage starts at the hold and has no hold of its own",
    );
    final beat = (stages.first["beats"]! as List).single as Map;
    expect(
      (beat["key"], beat["lengthMs"], beat["lengthFrom"]),
      ("Launch/intro/rise", 2000, "studio"),
      reason: "the beat's length should come from the studio",
    );
    final mark = (beat["marks"]! as List).single as Map;
    expect(
      (mark["key"], mark["atMs"], mark["atFrom"]),
      ("Launch/intro/rise@top", 1000, "code"),
      reason: "a mark the studio does not set keeps its share of the beat",
    );
    final drift = (stages.last["beats"]! as List).single as Map;
    expect(
      drift["lengthFrom"],
      "code",
      reason: "a beat the studio does not set keeps its code length",
    );
    final still = (slides.last["stages"]! as List).single as Map;
    expect(
      (still["startMs"], still["holdMs"], still["holdFrom"]),
      (6000 + (stages.last["lengthMs"]! as int), 3000, "code"),
      reason:
          "the next slide starts where the last one ended, and a hold of "
          "the deck's own overrides comes from the code",
    );
    expect(
      timeline(Overrides.none).text,
      allOf(contains("Launch/intro"), contains("Launch/intro/rise@top")),
      reason: "the text should list stages, beats and marks too",
    );
  });

  test("check reports rows no play reaches", () {
    final unreached = timeline(
      Overrides({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.hold.on("Launch/outro"): 1.seconds,
        StudioSetting.length.on("Launch/intro/rise"): 2.seconds,
        StudioSetting.length.on("Launch/intro/fall"): 1.seconds,
        StudioSetting.at.on("Launch/intro/rise@bottom"): 1.seconds,
      }),
    ).unreached;
    expect(unreached.toJson(), {
      "hold": ["Launch/outro"],
      "length": ["Launch/intro/fall"],
      "at": ["Launch/intro/rise@bottom"],
    }, reason: "each unreached cell should be named by its setting");
    expect(
      timeline(
        Overrides({StudioSetting.hold.on("Launch/intro"): 6.seconds}),
      ).unreached.isEmpty,
      isTrue,
      reason: "a row every play reaches is fine",
    );
  });
}
