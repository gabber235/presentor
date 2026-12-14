import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

final _clock = ClockSignal(start: 2, debugLabel: "clock");
final _seen = Signal.constant(0.0, debugLabel: "seen");

/// Starts the clock, lets it run for a second and waits with it running.
Iterable<Performer> _starts(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.set(_clock.speed, 1.0);
    yield* ref.waitFor(1.seconds);
  });
}

/// Notes what the clock shows, then stops it half a second later.
Iterable<Performer> _stops(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.set(_seen, ref.read(_clock));
    yield* ref.waitFor(500.ms);
    ref.set(_clock.speed, 0.0);
  });
}

/// Waits until the clock has passed 3 seconds.
Iterable<Performer> _waitsForThree(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    ref.set(_clock.speed, 2.0);
    yield* ref.waitUntil(() => ref.read(_clock) >= 3);
    ref.set(_clock.speed, 0.0);
  });
}

extension on Presentor {
  /// Plays [time] on, a frame at a time.
  void play(Duration time) {
    final end = elapsed + time;
    while (elapsed < end) {
      final next = Animator.frameAfter(elapsed);
      tick(next < end ? next : end);
    }
  }
}

void main() {
  Presentor present(
    List<Slide> slides, {
    PresentationPosition start = PresentationPosition.start,
  }) {
    final presentor = Presentor(
      signals: Signals(),
      slides: slides,
      start: start,
    );
    addTearDown(presentor.dispose);
    return presentor;
  }

  test("a clock stands still until it gets a speed", () {
    final signals = Signals();
    expect(signals.read(_clock), 2);

    signals.tick(1.seconds);
    expect(signals.read(_clock), 2, reason: "A new clock has no speed");

    signals
      ..set(_clock.speed, 0.5)
      ..tick(1.seconds);
    expect(
      signals.read(_clock),
      2.5,
      reason: "A tick should add the time that passed times the speed",
    );
  });

  test("a clock runs although nothing has read it yet", () {
    final signals = Signals()
      ..set(_clock.speed, 1.0)
      ..tick(1.seconds);

    expect(
      signals.read(_clock),
      3,
      reason: "Giving a clock a speed should be enough to make it run",
    );
  });

  test("a clock can be moved and swept like any number", () {
    final signals = Signals()
      ..set(_clock.speed, 1.0)
      ..set(_clock, 10.0)
      ..tick(1.seconds);

    expect(signals.read(_clock), 11, reason: "It should run on from there");
  });

  test("a running clock keeps the presentation awake while it waits", () {
    final presentor =
        present(const [
            _Chapter(_starts, id: "starts"),
            _Chapter(_stops, id: "stops"),
          ])
          ..tick(Duration.zero)
          ..play(3.seconds);

    expect(presentor.position.value, PresentationPosition.start);
    expect(
      presentor.awake.value,
      isTrue,
      reason: "A clock that runs changes the picture while nothing else does",
    );
    expect(presentor.signals.read(_clock), closeTo(5, 1e-6));

    presentor
      ..nextStage()
      ..play(2.seconds);
    expect(presentor.position.value, const PresentationPosition(1));
    expect(
      presentor.signals.read(_seen),
      closeTo(5, 0.05),
      reason: "The clock should run on into the next slide",
    );
    expect(
      presentor.awake.value,
      isFalse,
      reason: "A stopped clock should let the presentation rest",
    );
  });

  test("a jump lands on the clock as the play of the deck left it", () {
    const slides = [
      _Chapter(_starts, id: "starts"),
      _Chapter(_stops, id: "stops"),
    ];
    final jumped = present(slides, start: const PresentationPosition(1));

    expect(
      jumped.signals.read(_seen),
      closeTo(3, 0.02),
      reason:
          "The clock ran for the second the first slide took, with next "
          "pressed the moment it came to rest",
    );
    expect(jumped.signals.read(_clock), closeTo(3.5, 0.02));
    expect(jumped.signals.read(_clock.speed), 0);
  });

  test("a moment of a waiting stage shows the clock run on to it", () {
    final presentor = present(const [
      _Chapter(_starts, id: "starts"),
      _Chapter(_stops, id: "stops"),
    ])..jumpTo(PresentationPosition.start, time: 3.seconds);

    expect(
      presentor.signals.read(_clock),
      closeTo(5, 1e-6),
      reason:
          "Three seconds into the stage the clock has run for three seconds, "
          "as it does while the presenter talks",
    );

    presentor.jumpTo(PresentationPosition.start, time: 4.seconds);
    expect(
      presentor.signals.read(_clock),
      closeTo(6, 1e-6),
      reason: "Playing on from the moment shown should run the clock on",
    );
  });

  test("going back puts the clock back", () {
    final presentor =
        present(const [
            _Chapter(_starts, id: "starts"),
            _Chapter(_stops, id: "stops"),
          ])
          ..tick(Duration.zero)
          ..play(10.seconds)
          ..nextStage()
          ..play(1.seconds)
          ..previousSlide();

    expect(
      presentor.signals.read(_clock),
      closeTo(3, 0.02),
      reason: "Going back shows the stage as the play of the deck has it",
    );
  });

  test("a script waits until the world gets somewhere", () {
    final presentor = present(const [
      _Chapter(_waitsForThree, id: "waitsForThree"),
    ])..jumpTo(PresentationPosition.start);

    expect(presentor.signals.read(_clock), closeTo(3, 0.04));
    expect(presentor.signals.read(_clock.speed), 0);
  });
}
