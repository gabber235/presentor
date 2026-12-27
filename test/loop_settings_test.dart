import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Launch extends Slide {
  const _Launch(this.generator);

  final ScriptGenerator generator;

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) => generator(ref);
}

final _height = Signal.constant(0.0, debugLabel: "height");

/// Stage `fall` bounces three times, each round a beat `drop` of 200 ms
/// with a mark `hit` halfway.
Iterable<Script> _bounces(AnimationRef ref) sync* {
  yield ref.stage("fall", (ref) sync* {
    yield ref.loop(
      "bounce",
      () => Beat(
        "drop",
        200.ms,
        (time) => _height(1.0, time),
        marks: {"hit": 0.5},
      ),
      times: 3,
    );
  });
}

/// Stage `pulse` that pulses forever beside its script, a beat `beat` of
/// 100 ms per round, for as long as the stage is up.
Iterable<Script> _forever(AnimationRef ref) sync* {
  yield ref.stage("pulse", (ref) sync* {
    yield fork(
      ref.loop(
        "glow",
        () => Beat("beat", 100.ms, (time) => _height(1.0, time)),
      ),
    );
    yield wait(1.seconds);
  });
}

List<ScriptBeat> _beatsOf(ScriptGenerator script, Overrides overrides) =>
    Playthrough([_Launch(script)], overrides: overrides).steps(0).single.beats;

void main() {
  setUp(Playthrough.forgetShared);

  test("a key without a round sets every round of a loop", () {
    final beats = _beatsOf(
      _bounces,
      Overrides({
        StudioSetting.length.on("Launch/fall/bounce/drop"): 300.ms,
        StudioSetting.at.on("Launch/fall/bounce/drop@hit"): 100.ms,
      }),
    );
    expect(
      [for (final beat in beats) beat.length],
      [300.ms, 300.ms, 300.ms],
      reason: "The length set for the loop's name applies to every round",
    );
    expect(
      [for (final beat in beats) beat.marks.values.single],
      [100.ms, 100.ms, 100.ms],
      reason: "The mark set for the loop's name applies to every round",
    );
    expect(
      [for (final beat in beats) beat.key],
      [
        "Launch/fall/bounce#1/drop",
        "Launch/fall/bounce#2/drop",
        "Launch/fall/bounce#3/drop",
      ],
      reason: "Every round keeps its own key",
    );
  });

  test("a key with a round wins over the key without one", () {
    final beats = _beatsOf(
      _bounces,
      Overrides({
        StudioSetting.length.on("Launch/fall/bounce/drop"): 300.ms,
        StudioSetting.length.on("Launch/fall/bounce#2/drop"): 100.ms,
      }),
    );
    expect(
      [for (final beat in beats) beat.length],
      [300.ms, 100.ms, 300.ms],
      reason: "The second round has a length of its own",
    );
  });

  test("an endless loop can be retimed by its name", () {
    final beats = _beatsOf(
      _forever,
      Overrides({StudioSetting.length.on("Launch/pulse/glow/beat"): 250.ms}),
    );
    expect(
      beats.length,
      greaterThanOrEqualTo(4),
      reason: "The loop plays rounds for as long as the stage is up",
    );
    expect(
      beats.every((beat) => beat.length == 250.ms),
      isTrue,
      reason: "Every round of the endless loop takes the length of its name",
    );
  });

  test("the key of a name covers what it addresses", () {
    expect(
      ScriptKey.withoutRounds("Launch/fall/bounce#12/drop@hit"),
      "Launch/fall/bounce/drop@hit",
      reason: "Leaving out the rounds gives the name of every round",
    );
    expect(
      ScriptKey.scoped("Launch", "fall"),
      "Launch/fall",
      reason: "A name in a scope joins them with a slash",
    );
    expect(
      ScriptKey.scoped("", "fall"),
      "fall",
      reason: "A name in the empty scope is the name alone",
    );
    expect(
      ScriptKey.round("bounce", 2),
      "bounce#2",
      reason: "A round follows its loop's name",
    );
    expect(
      ScriptKey.mark("Launch/fall/drop", "hit"),
      "Launch/fall/drop@hit",
      reason: "A mark follows its beat's key",
    );
    expect(
      ScriptKey.covers("Launch/fall/bounce/drop", "Launch/fall/bounce#3/drop"),
      isTrue,
      reason: "A key without rounds covers every round",
    );
    expect(
      ScriptKey.covers(
        "Launch/fall/bounce#2/drop",
        "Launch/fall/bounce#3/drop",
      ),
      isFalse,
      reason: "A key with a round covers only that round",
    );
  });
}
