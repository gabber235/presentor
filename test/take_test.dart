import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

final _progress = Signal.constant(0.0, debugLabel: "progress");

/// Moves [_progress] from 0 to 1 in its first stage and from 1 to 2 in its
/// second, linearly over a second each.
class _TweenSlide extends Slide {
  const _TweenSlide();

  @override
  String get id => "_TweenSlide";

  @override
  Widget build(BuildContext context) => Center(
    child: ConsumerBuilder(
      builder: (context, ref) => Container(
        width: 100 + 400 * ref.watch(_progress),
        height: 100,
        color: const Color(0xFF3366FF),
      ),
    ),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      yield* ref(_progress(1.0, 1.seconds, curve: Curves.linear));
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_progress(2.0, 1.seconds, curve: Curves.linear));
    });
  }
}

final _glow = Signal.constant(0.0, debugLabel: "glow");
final _seed = Signal.constant(0.0, debugLabel: "seed");

/// How often [_LoopingSlide]'s script started from its beginning.
var _scriptStarts = 0;

/// Tweens [_progress] in its second stage with a random end, while [_glow]
/// loops in the background from the first stage on.
class _LoopingSlide extends Slide {
  const _LoopingSlide();

  @override
  String get id => "_LoopingSlide";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) =>
        Text("${ref.watch(_progress)} ${ref.watch(_glow)}"),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      _scriptStarts++;
      yield ref.loopScript("glow", (ref) sync* {
        yield* ref(_glow(1.0, 300.ms));
        ref.set(_seed, random.nextDouble());
        yield* ref(_glow(0.0, 170.ms));
      });
    });
    yield* ref.stage("two", (ref) sync* {
      yield* ref(_progress(1.0 + random.nextDouble(), 1.seconds));
    });
  }
}

const _deck = Deck(
  title: "Takes",
  slides: [_TweenSlide(), _LoopingSlide()],
  designSize: Size(800, 450),
);

/// Climbs [_progress] to 1 in a beat of a second.
class _BeatSlide extends Slide {
  const _BeatSlide();

  @override
  String get id => "_BeatSlide";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("climb", (ref) sync* {
      yield* ref.beat(
        "rise",
        1.seconds,
        (time) => _progress(1.0, time, curve: Curves.linear),
      );
    });
  }
}

final _slower = Overrides({
  StudioSetting.length.on("_BeatSlide/climb/rise"): 2.seconds,
});

void main() {
  testWidgets("shows a stage at a moment after it began", (tester) async {
    final take = await tester.take(_deck, 0);

    await take.seek(stage: 1, time: 500.ms);
    expect(
      take.read(_progress),
      closeTo(1.5, 0.02),
      reason:
          "Half a second into the second stage, the tween from 1 to 2 should "
          "be half way",
    );

    await take.seek(stage: 0, time: 250.ms);
    expect(
      take.read(_progress),
      closeTo(0.25, 0.02),
      reason: "Seeking back to an earlier moment should replay to it",
    );
  });

  testWidgets("plays the deck's timing, or the timing it is given", (
    tester,
  ) async {
    const deck = Deck(
      title: "Timed",
      slides: [_BeatSlide()],
      designSize: Size(800, 450),
    );
    final timed = await tester.take(deck.copyWith(overrides: _slower), 0);
    await timed.seek(stage: 0, time: 1.seconds);
    expect(
      timed.read(_progress),
      closeTo(0.5, 0.01),
      reason: "The deck's timing makes the beat last two seconds",
    );
    final given = await tester.take(deck, 0, overrides: _slower);
    await given.seek(stage: 0, time: 1.seconds);
    expect(
      given.read(_progress),
      closeTo(0.5, 0.01),
      reason: "A take plays the timing it is given",
    );
    final plain = await tester.take(deck, 0);
    await plain.seek(stage: 0, time: 1.seconds);
    expect(
      plain.read(_progress),
      1.0,
      reason: "Without a timing the beat keeps its length in code",
    );
  });

  testWidgets("knows how long each stage animates", (tester) async {
    final take = await tester.take(_deck, 0);

    expect(
      [for (final step in take.script) step.duration.inMilliseconds],
      [for (final _ in range(2)) inInclusiveRange(990, 1010)],
      reason: "Each stage should animate for its one second tween",
    );
  });

  testWidgets("draws the same picture for the same moment", (tester) async {
    final take = await tester.take(_deck, 0);

    await take.seek(stage: 1, time: 300.ms);
    final first = await take.png(scale: 0.5);
    await take.seek(stage: 0, time: 900.ms);
    await take.seek(stage: 1, time: 300.ms);
    final second = await take.png(scale: 0.5);

    expect(first, second, reason: "A take should draw deterministically");
    final image = await tester.runAsync(() => decodeImageFromList(first));
    expect(
      (image!.width, image.height),
      (400, 225),
      reason: "The picture should be the canvas drawn at the given scale",
    );
  });

  testWidgets("plays a film forward instead of replaying each frame", (
    tester,
  ) async {
    final take = await tester.take(_deck, 1);
    await take.seek(stage: 1);
    final starts = _scriptStarts;

    await take.play(1, from: 37.ms, to: 2.seconds);

    expect(
      _scriptStarts,
      starts,
      reason:
          "Moving forward within a stage should play on from the moment "
          "shown, not start the script again",
    );
  });

  testWidgets("a moment played forward equals the same moment sought", (
    tester,
  ) async {
    final take = await tester.take(_deck, 1);
    await take.seek(stage: 1, time: 100.ms);
    await take.play(1, from: 100.ms, to: 1700.ms);
    final (played, time) = (take.values, take.time);

    await take.seek(stage: 0);
    await take.seek(stage: 1, time: time);
    final sought = take.values;

    expect(
      played,
      sought,
      reason:
          "Playing forward should show what replaying from the start shows, "
          "for the script, the background loop and the random choices",
    );
  });
}

extension on Take {
  /// Seeks to every moment of [stage] from [from] to [to], [step] apart, on
  /// the animator's frame grid as films are.
  Future<void> play(
    int stage, {
    required Duration from,
    required Duration to,
    Duration step = const Duration(milliseconds: 37),
  }) async {
    for (var time = from; time <= to; time += step) {
      await seek(stage: stage, time: Animator.onFrame(time));
    }
  }
}

Iterable<int> range(int count) => Iterable.generate(count);
