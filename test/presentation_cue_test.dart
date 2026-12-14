import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.waitFor(100.ms);
      yield* ref.beat("rise", 200.ms, (time) => _height(1.0, time));
    });
    yield* ref.stage("fall", (ref) sync* {
      yield ref.loopScript("bounce", (ref) sync* {
        yield* ref.beat("drop", 300.ms, (time) => _height(0.0, time));
      });
    });
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  test("a presentation tells each stage and beat it plays forward", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Launch()]);
    addTearDown(presentor.dispose);
    final cues = <(String, Duration)>[];
    presentor.addCueListener((key, at) => cues.add((key, at)));

    for (var time = Duration.zero; time <= 500.ms; time += 50.ms) {
      presentor.tick(time);
    }
    presentor.nextStage();
    for (var time = 550.ms; time <= 1200.ms; time += 50.ms) {
      presentor.tick(time);
    }

    expect(cues.take(3), [
      ("Launch/intro", Duration.zero),
      ("Launch/intro/rise", 100.ms),
      ("Launch/fall", 500.ms),
    ], reason: "each stage and beat should be told at the moment it started");
    final rounds = cues.skip(3).toList();
    expect(
      [for (final (key, _) in rounds) key],
      [
        "Launch/fall/bounce#1/drop",
        "Launch/fall/bounce#2/drop",
        "Launch/fall/bounce#3/drop",
      ],
      reason: "a loop's beat should be told every round, with its round",
    );
    expect(
      rounds.first.$2,
      500.ms,
      reason: "the first round starts with its stage",
    );
    for (var round = 1; round < rounds.length; round++) {
      expect(
        (rounds[round].$2 - rounds[round - 1].$2).inMilliseconds,
        inInclusiveRange(300, 350),
        reason:
            "round ${round + 1} should be told when it started, a beat after "
            "the round before and within one tick of it",
      );
    }

    cues.clear();
    presentor.previousStage();
    expect(
      cues,
      isEmpty,
      reason: "going back plays the script again without telling it",
    );
  });
}
