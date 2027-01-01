import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _height = Signal.constant(0.0, debugLabel: "height");
final _turned = ClockSignal(debugLabel: "turned");

class _Climbs extends Slide {
  const _Climbs();

  @override
  String get id => "Climbs";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("climb", (ref) sync* {
      ref.set(_turned.speed, 1.0);
      yield ref.beat(
        "rise",
        1.seconds,
        (time) => _height(1, time, curve: Curves.linear),
        marks: const {"half": .5},
      );
      yield ref.beat(
        "settle",
        600.ms,
        (time) => _height(2, time, curve: Curves.linear),
        wait: 400.ms,
      );
    });
    yield ref.stage("fall", (ref) sync* {
      yield ref.beat(
        "drop",
        1.seconds,
        (time) => _height(0, time, curve: Curves.linear),
      );
    });
  }
}

const _slides = [_Climbs()];
const _climb = "Climbs/climb";

Overrides _at(double speed, [Map<StudioCell, Object> more = const {}]) =>
    Overrides({StudioSetting.speed.on(_climb): speed, ...more});

StudioTimeline _timeline(Overrides overrides) => StudioTimeline.of(
  Playthrough(_slides, overrides: overrides),
  studio: StudioLayer.none,
);

Presentor _live(Overrides overrides, {void Function(StudioCue)? onCue}) {
  final presentor = Presentor(
    signals: Signals(overrides: overrides),
    slides: _slides,
  );
  addTearDown(presentor.dispose);
  presentor.listen((event) {
    if (event case PresentationCue(:final cue)) onCue?.call(cue);
  });
  return presentor..tick(Duration.zero);
}

extension on Presentor {
  void playTo(Duration time) {
    for (var frame = 1; elapsed < time; frame++) {
      final next = Duration(microseconds: frame * 1000000 ~/ 60);
      if (next > elapsed) tick(next < time ? next : time);
    }
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  void near(Duration actual, Duration expected, String reason) => expect(
    (actual - expected).abs(),
    lessThanOrEqualTo(17.ms),
    reason: "$reason: $actual should be $expected",
  );

  for (final speed in [2.0, .5]) {
    test("a stage at $speed times the pace has its times that much closer", () {
      final stage = _timeline(_at(speed)).stages.first;
      final [rise, settle] = stage.beats;

      near(stage.rests, 2.seconds * (1 / speed), "the stage should rest");
      near(rise.length, 1.seconds * (1 / speed), "the rise should last");
      near(rise.marks.single.at, 500.ms * (1 / speed), "its mark should be");
      near(
        settle.start - stage.start,
        1400.ms * (1 / speed),
        "the second beat should start",
      );
      near(settle.wait, 400.ms * (1 / speed), "its wait should last");
      expect(stage.speed, speed, reason: "the timeline should tell the speed");
    });

    test("a live talk moves $speed times as fast, its clocks too", () {
      final presentor = _live(_at(speed))..playTo(500.ms * (1 / speed));
      expect(
        presentor.signals.read(_height),
        closeTo(.5, .02),
        reason: "half the rise should have played",
      );
      expect(
        presentor.signals.read(_turned),
        closeTo(.5, .02),
        reason: "a clock should run along with the motion",
      );
    });
  }

  test("a stage at rest and the stage after it play as written", () {
    final presentor = _live(_at(2))..playTo(1100.ms);
    final turned = presentor.signals.read(_turned);
    presentor.playTo(2100.ms);
    expect(
      presentor.signals.read(_turned) - turned,
      closeTo(1, .02),
      reason: "what moves on at rest should be back at its own pace",
    );
    presentor
      ..nextStage()
      ..playTo(presentor.elapsed + 500.ms);
    expect(
      presentor.signals.read(_height),
      closeTo(1, .05),
      reason: "only the stage that was sped up should be faster",
    );
  });

  test("the cues of a faster stage come when its motion does", () {
    final cues = <String, Duration>{};
    _live(_at(2), onCue: (cue) => cues[cue.key] = cue.at).playTo(1200.ms);
    expect(cues, isNotEmpty, reason: "the talk should tell its cues");
    near(cues["$_climb/rise@half"]!, 250.ms, "the mark should be told");
    near(cues["$_climb/settle"]!, 700.ms, "the second beat should be told");
  });

  test("a hold at rest keeps its length at any speed", () {
    final hold = {StudioSetting.hold.on(_climb): 3.seconds};
    for (final speed in [1.0, 2.0]) {
      near(
        _timeline(_at(speed, hold)).stages.first.length,
        3.seconds,
        "the hold should last at $speed",
      );
    }
  });

  test("the length and wait of a beat are set at the pace of the script", () {
    final stage = _timeline(
      _at(2, {
        StudioSetting.length.on("$_climb/rise"): 2.seconds,
        StudioSetting.wait.on("$_climb/settle"): 800.ms,
      }),
    ).stages.first;
    near(stage.beats.first.length, 1.seconds, "the rise should last");
    near(stage.beats.last.wait, 400.ms, "the wait should last");
  });

  test("a forecast of another speed comes true", () {
    final before = Playthrough(_slides)..playAhead(() => true);
    for (final overrides in [
      _at(2),
      _at(1.333),
      _at(.5),
      _at(2, {StudioSetting.length.on("$_climb/rise"): 600.ms}),
      _at(2, {StudioSetting.hold.on(_climb): 1.seconds}),
    ]) {
      final expected = before.withOverrides(overrides).expectedSteps(0);
      final played = Playthrough(_slides, overrides: overrides).steps(0);
      for (final (index, step) in expected.indexed) {
        near(step.duration, played[index].duration, "${step.key} should rest");
        for (final (at, beat) in step.beats.indexed) {
          final real = played[index].beats[at];
          near(beat.start, real.start, "${beat.key} should start");
          near(beat.length, real.length, "${beat.key} should last");
          expect(
            beat.speed,
            real.speed,
            reason: "${beat.key} should be at the same speed",
          );
        }
      }
    }
  });
}
