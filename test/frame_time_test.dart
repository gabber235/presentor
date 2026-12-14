import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.id, this.script);

  @override
  final String id;

  final AnimationGenerator script;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);
}

final _moved = Signal.constant(0.0, debugLabel: "moved");

/// A slide [id] of [count] stages named `s0`, `s1` and on, each moving
/// for [motion], planned for [plan] when given.
_Chapter _chapter(String id, int count, {Duration? motion, Duration? plan}) =>
    _Chapter(id, (ref) sync* {
      for (var stage = 0; stage < count; stage++) {
        yield* ref.stage("s$stage", (ref) sync* {
          if (plan != null) ref.plan(plan);
          yield* ref(_moved(stage + 1.0, motion ?? 100.ms));
        });
      }
    });

/// Frame [frame] of a film at 60 frames a second, as the deck tool films
/// one: at the whole microsecond at or below the sixtieth.
Duration _filmFrame(int frame) => Duration(microseconds: frame * 1000000 ~/ 60);

/// The moments a film of [slides] with [autoplay] and [overrides] moves on
/// to each next stage, up to [count] of them.
List<Duration> _filmedPresses(
  List<Slide> slides,
  Autoplay autoplay,
  Overrides overrides,
  int count,
) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: slides,
    autoplay: autoplay,
  );
  addTearDown(presentor.dispose);
  final presses = <Duration>[];
  var shown = presentor.position.value;
  for (var frame = 0; presses.length < count && frame < 60 * 120; frame++) {
    final time = _filmFrame(frame);
    presentor.tick(time);
    if (presentor.position.value == shown) continue;
    shown = presentor.position.value;
    presses.add(time);
  }
  return presses;
}

/// Where the studio timeline of [slides] with [autoplay] and [overrides]
/// starts each stage after the first.
List<Duration> _timelineStarts(
  List<Slide> slides,
  Autoplay autoplay,
  Overrides overrides,
) {
  final timeline = StudioTimeline.of(
    Playthrough(slides, overrides: overrides, pacing: autoplay.pacing),
    studio: StudioLayer.none,
  );
  return [
    for (final slide in timeline.slides)
      for (final stage in slide.stages) stage.start,
  ].skip(1).toList();
}

/// Holds of [frames] sixtieths each, rounded to the millisecond as the
/// studio writes them, on the stages of slide [id].
Overrides _holds(String id, List<int> frames) => Overrides({
  for (final (stage, count) in frames.indexed)
    StudioSetting.hold.on("$id/s$stage"): Duration(
      milliseconds: (count * 1000 / 60).round(),
    ),
});

void _expectSameFrames(
  List<Slide> slides,
  Autoplay autoplay,
  Overrides overrides,
  String reason,
) {
  final starts = _timelineStarts(slides, autoplay, overrides);
  expect(
    _filmedPresses(slides, autoplay, overrides, starts.length),
    starts,
    reason: reason,
  );
}

void main() {
  setUp(Playthrough.forgetShared);

  const autoplay = Autoplay(step: Duration(seconds: 1), loop: false);

  test("holds of 1017 ms press next on the film's frame stage after stage", () {
    final slides = [_chapter("a", 10), _chapter("b", 2)];
    _expectSameFrames(
      slides,
      autoplay,
      Overrides({
        for (var stage = 0; stage < 10; stage++)
          StudioSetting.hold.on("a/s$stage"): 1017.ms,
      }),
      "Every stage should start on the moment a film presses next, with no "
      "microseconds of drift over ten holds that are no whole 50 ms",
    );
  });

  test("mixed holds of 61 to 67 frames over 20 stages press on the film's "
      "frame", () {
    final frames = [
      for (var round = 0; round < 4; round++) ...[61, 62, 64, 65, 67],
    ];
    final slides = [_chapter("a", 20), _chapter("b", 12), _chapter("c", 1)];
    _expectSameFrames(
      slides,
      autoplay,
      _holds("a", frames).merge(_holds("b", frames.take(12).toList())),
      "Twenty stages of mixed holds and a second slide should start each "
      "stage on the frame a film presses it on",
    );
  });

  test("plans that are no whole 50 ms press on the film's frame", () {
    final slides = [
      _chapter("a", 12, plan: 1017.ms),
      _chapter("b", 3, plan: 1083.ms),
    ];
    _expectSameFrames(
      slides,
      autoplay,
      Overrides.none,
      "A stage paced by its plan should start the next on the film's frame",
    );
  });

  test("a stage whose rest decides its press starts the next on the film's "
      "frame", () {
    final slides = [
      _chapter("a", 12, motion: 1010.ms),
      _chapter("b", 3, motion: 1010.ms),
    ];
    _expectSameFrames(
      slides,
      const Autoplay(step: Duration(milliseconds: 400), loop: false),
      Overrides.none,
      "A stage still moving at its step should press next on the frame it "
      "comes to rest on, as a film does, stage after stage",
    );
  });
}
