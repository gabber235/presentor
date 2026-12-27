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
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield wait(100.ms);
      yield ref.beat("rise", 200.ms, (time) => _height(1.0, time));
    });
    yield ref.stage("fall", (ref) sync* {
      yield fork(
        ref.loop("bounce", (ref) sync* {
          yield ref.beat("drop", 300.ms, (time) => _height(0.0, time));
        }),
      );
    });
  }
}

class _Orbit extends Slide {
  const _Orbit();

  @override
  String get id => "Orbit";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("climb", (ref) sync* {
      yield ref.beat("burn", 100.ms, (time) => _height(1.0, time));
    });
    yield ref.stage("coast", (ref) sync* {
      yield ref.beat("drift", 100.ms, (time) => _height(0.0, time));
    });
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  test("a presentation tells each stage and beat it plays forward", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Launch()]);
    addTearDown(presentor.dispose);
    final cues = <(String, Duration)>[];
    presentor.listen((event) {
      if (event is! PresentationCue) return;
      final cue = event.cue;
      if (cue.kind != StudioKind.mark) cues.add((cue.key, cue.at));
    });

    for (var time = Duration.zero; time <= 500.ms; time += 50.ms) {
      presentor.tick(time);
    }
    presentor.nextStage();
    for (var time = 550.ms; time <= 1200.ms; time += 50.ms) {
      presentor.tick(time);
    }

    expect(
      cues.take(3),
      [
        ("Launch/intro", Duration.zero),
        ("Launch/intro/rise", 100.ms),
        ("Launch/fall", 550.ms),
      ],
      reason:
          "each stage and beat should be told at the moment it started; a stage pressed while the presentation rests starts on the tick after the press, which plays no time",
    );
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
      [for (final (_, at) in rounds) at],
      [550.ms, 850.ms, 1150.ms],
      reason:
          "each round should be told at the moment it started, one beat "
          "after the round before: round 2 starts on time",
    );

    cues.clear();
    presentor.previousStage();
    expect(
      cues,
      isEmpty,
      reason: "going back plays the script again without telling it",
    );
  });

  test("a jump tells nothing of what it plays again to show its stage", () {
    final presentor = Presentor(signals: Signals(), slides: const [_Launch()]);
    addTearDown(presentor.dispose);
    final cues = <String>[];
    presentor
      ..listen((event) {
        if (event case PresentationCue(:final cue, isReview: false)) {
          cues.add(cue.key);
        }
      })
      ..tick(Duration.zero)
      ..jumpTo(const PresentationPosition(0, 1));
    for (var time = 50.ms; time <= 500.ms; time += 50.ms) {
      presentor.tick(time);
    }

    expect(
      cues,
      isNot(contains("Launch/intro/rise")),
      reason: "the beat of the stage jumped over was only played again",
    );
    expect(
      cues.where((key) => key == "Launch/fall"),
      isEmpty,
      reason: "the stage jumped to was shown by playing it again, not played",
    );
    expect(
      cues,
      contains("Launch/fall/bounce#2/drop"),
      reason: "a round that plays after the jump is played forward",
    );
  });

  test("going back a slide drops the cues the rest held", () {
    final presentor = Presentor(
      signals: Signals(),
      slides: const [_Launch(), _Orbit()],
    );
    addTearDown(presentor.dispose);
    final cues = <String>[];
    presentor
      ..listen((event) {
        if (event case PresentationCue(:final cue, isReview: false)) {
          cues.add(cue.key);
        }
      })
      ..jumpTo(const PresentationPosition(1, 0));
    for (var time = Duration.zero; time <= 500.ms; time += 50.ms) {
      presentor.tick(time);
    }
    cues.clear();

    presentor
      ..nextStage()
      ..previousSlide(tick: false)
      ..tick(550.ms);

    expect(
      cues,
      isNot(contains("Orbit/coast")),
      reason:
          "a stage pressed while the presentation rested and left by going "
          "back a slide before the next tick should never be told",
    );
  });
}
