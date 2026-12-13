import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _time = ClockSignal(debugLabel: "chart time");
final _other = ClockSignal(debugLabel: "other time");

/// A chart that scrolls to its own clock.
final _chart = BoxActor(
  "chart",
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
  clocks: [_time],
);

final _plain = BoxActor(
  "plain",
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
);

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

/// Brings both actors on and starts both clocks.
Iterable<Performer> _enters(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(
      [
        _chart.fadeIn(duration: Duration.zero),
        _plain.fadeIn(duration: Duration.zero),
      ].all(),
    );
    ref
      ..set(_time.speed, 1.0)
      ..set(_other.speed, 1.0);
  });
}

/// Clears the stage without naming anything on it.
Iterable<Performer> _clears(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref.leaveOthers(const [], duration: 500.ms);
  });
}

extension on Presentor {
  /// Plays on for [time] in 10 ms frames.
  void play(Duration time) {
    final until = elapsed + time;
    while (elapsed < until) {
      tick(elapsed + 10.ms);
    }
  }
}

void main() {
  const deck = [
    _Chapter(_enters, id: "enters"),
    _Chapter(_clears, id: "clears"),
  ];

  Presentor present({PresentationPosition start = PresentationPosition.start}) {
    final presentor = Presentor(signals: Signals(), slides: deck, start: start);
    addTearDown(presentor.dispose);
    return presentor..tick(Duration.zero);
  }

  test("an actor's clock runs on while the actor leaves and stands still "
      "once it has left", () {
    final presentor = present()
      ..play(2.seconds)
      ..nextStage()
      ..play(300.ms);
    final leaving = presentor.signals.read(_time);
    expect(leaving, closeTo(2.3, 0.05), reason: "It still fades out");
    expect(presentor.signals.read(_time.speed), 1);

    presentor.play(1.seconds);
    final stopped = presentor.signals.read(_time);
    presentor.play(2.seconds);

    expect(presentor.signals.read(Cast.onStage).contains(_chart), isFalse);
    expect(presentor.signals.read(_time.speed), 0);
    expect(stopped, closeTo(2.5, 0.05));
    expect(presentor.signals.read(_time), stopped);
  });

  test("a clock that is no actor's runs on when the stage is cleared", () {
    final presentor = present()
      ..play(2.seconds)
      ..nextStage()
      ..play(3.seconds);

    expect(presentor.signals.read(Cast.onStage).contains(_plain), isFalse);
    expect(presentor.signals.read(_other.speed), 1);
    expect(presentor.signals.read(_other), closeTo(5, 0.05));
  });

  test("going back to the slide before starts the clock again", () {
    final presentor = present()
      ..play(2.seconds)
      ..nextStage()
      ..play(2.seconds)
      ..previousSlide();
    final back = presentor.signals.read(_time);
    presentor.play(1.seconds);

    expect(presentor.signals.read(_time.speed), 1);
    expect(presentor.signals.read(_time), closeTo(back + 1, 0.05));
  });
}
