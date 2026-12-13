import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.generator);

  @override
  String get id => "_Chapter";

  final AnimationGenerator generator;

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

final _clock = ClockSignal(debugLabel: "rest clock");
final _after = Signal.constant(0.0, debugLabel: "after the rest");

/// Rests for 5 seconds unless [_clock] passes [giveWayAt] seconds first,
/// then takes 300 ms more.
List<ScriptStep> _rest({required double giveWayAt}) => Playthrough([
  _Chapter((ref) sync* {
    yield* ref.stage("one", (ref) sync* {
      ref.set(_clock.speed, 1.0);
      yield* ref.waitFor(
        5.seconds,
        unless: () => ref.read(_clock) >= giveWayAt,
      );
      yield* ref(_after(1, 300.ms));
    });
  }),
]).steps(0);

void main() {
  test("a wait lasts its whole time while nothing makes it give way", () {
    final stage = _rest(giveWayAt: 60).single;

    expect(stage.duration, greaterThanOrEqualTo(5300.ms));
    expect(stage.duration, lessThan(5400.ms));
  });

  test("a wait gives way at the tick at which its condition holds", () {
    final stage = _rest(giveWayAt: 1).single;

    expect(
      stage.duration,
      greaterThanOrEqualTo(1300.ms),
      reason: "The rest should last until the clock reached a second",
    );
    expect(
      stage.duration,
      lessThan(1400.ms),
      reason: "The step after the rest should start as it gives way",
    );
  });
}
