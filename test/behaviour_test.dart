import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _clock = ClockSignal(debugLabel: "drum clock");
final _beats = Signal.constant(0, debugLabel: "drum beats");
final _tempo = Signal.constant(1.0, debugLabel: "drum tempo");

/// Beats once every [_tempo] seconds of its clock while it is on stage.
final _drum = BoxActor(
  "drum",
  const Place.rect(Rect.fromLTWH(0, 0, 100, 100)),
  (context) => const SizedBox(),
  behaviour: (ref) sync* {
    while (true) {
      yield* ref.waitUntil(
        () => ref.read(_clock) >= (ref.read(_beats) + 1) * ref.read(_tempo),
      );
      ref.update(_beats, (beats) => beats + 1);
    }
  },
);

class _Chapter extends Slide {
  const _Chapter(this.generator, {this.id = "_Chapter"});

  @override
  final String id;

  final AnimationGenerator generator;

  @override
  Iterable<Performer> animation(AnimationRef ref) => generator(ref);
}

/// Brings the drum on stage and starts its clock, then rests for 2 seconds
/// before it waits.
Iterable<Performer> _drumEnters(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_drum.fadeIn(duration: Duration.zero));
    ref.set(_clock.speed, 1.0);
    yield* ref.waitFor(2.seconds);
  });
}

Iterable<Performer> _rests(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref.waitFor(2.seconds);
  });
}

Iterable<Performer> _drumLeaves(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_drum.leave(duration: Duration.zero));
    yield* ref.waitFor(2.seconds);
  });
}

extension on Presentor {
  /// Plays [seconds] of frames.
  void play(int seconds) {
    for (var frame = 0; frame < seconds * 60; frame++) {
      tick(Animator.frameAfter(elapsed));
    }
  }

  int get beats => signals.read(_beats);
}

void main() {
  const deck = [
    _Chapter(_drumEnters, id: "drumEnters"),
    _Chapter(_rests, id: "rests"),
    _Chapter(_drumLeaves, id: "drumLeaves"),
  ];

  Presentor present({PresentationPosition start = PresentationPosition.start}) {
    final presentor = Presentor(signals: Signals(), slides: deck, start: start);
    addTearDown(presentor.dispose);
    return presentor;
  }

  test("an actor on stage keeps doing what it does while a slide waits", () {
    final presentor = present()
      ..tick(Duration.zero)
      ..play(5);

    expect(
      presentor.beats,
      inInclusiveRange(4, 5),
      reason: "The drum should beat on after the script came to rest",
    );
  });

  test("a behaviour plays on in a slide that never mentions it", () {
    final presentor = present()
      ..tick(Duration.zero)
      ..play(3)
      ..nextStage();
    final atTurn = presentor.beats;
    presentor.play(3);

    expect(presentor.position.value, const PresentationPosition(1));
    expect(
      presentor.beats,
      greaterThanOrEqualTo(atTurn + 2),
      reason: "The next slide starts no loop, the drum is still on stage",
    );
  });

  test("a behaviour follows the signals a slide changes", () {
    final presentor = present()
      ..tick(Duration.zero)
      ..play(2);
    presentor.signals.set(_tempo, 0.25);
    final before = presentor.beats;
    presentor.play(1);

    expect(presentor.beats, greaterThan(before + 2));
  });

  test("a behaviour ends when its actor leaves the stage", () {
    final presentor = present(start: const PresentationPosition(2))..play(1);
    final afterLeaving = presentor.beats;
    presentor.play(3);

    expect(presentor.signals.read(Cast.onStage).contains(_drum), isFalse);
    expect(presentor.beats, afterLeaving);
  });

  test("jumping to a slide shows the behaviour where playing shows it", () {
    final played = present()
      ..tick(Duration.zero)
      ..play(2)
      ..nextStage()
      ..play(3);
    final jumped = present(start: const PresentationPosition(1))..play(1);
    jumped.tick(Animator.frameAfter(jumped.elapsed));

    expect(
      Playthrough(deck).worldAt(1)[_beats]?.value,
      2,
      reason: "The drum beat for the two seconds the first slide took",
    );
    expect(
      jumped.beats,
      5,
      reason:
          "A jump shows the slide once its two seconds have played, and "
          "the drum should pick up from its clock for a second and a frame "
          "more, past the beat its clock reaches on the second",
    );
    expect(
      played.beats,
      closeTo(jumped.beats, 1),
      reason: "Playing and jumping should show the drum on the same beat",
    );
  });

  test("an actor without a behaviour that leaves ends no script", () {
    final prop = BoxActor(
      "prop",
      const Place.rect(Rect.fromLTWH(0, 0, 10, 10)),
      (context) => const SizedBox(),
    );
    final presentor = Presentor(
      signals: Signals(),
      slides: [
        _Chapter((ref) sync* {
          yield* ref.stage("one", (ref) sync* {
            yield* ref(prop.fadeIn(duration: 100.ms));
            yield* ref(prop.leave(duration: 100.ms));
            ref.set(_tempo, 7.0);
          });
        }),
      ],
    );
    addTearDown(presentor.dispose);
    presentor
      ..tick(Duration.zero)
      ..play(1);

    expect(
      presentor.signals.read(_tempo),
      7,
      reason: "The script of the slide should play on after the actor left",
    );
  });

  test("going back puts a behaviour back where it was", () {
    final presentor = present(start: const PresentationPosition(1))
      ..play(4)
      ..previousSlide();

    expect(presentor.position.value, PresentationPosition.start);
    expect(
      presentor.beats,
      2,
      reason: "The first slide should show its last stage as it was",
    );
    presentor.play(2);
    expect(
      presentor.beats,
      greaterThanOrEqualTo(3),
      reason: "The drum should beat on from there",
    );
  });
}
