import "package:flutter/animation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _climb = Signal.constant(0.0, debugLabel: "climb");
final _beats = Signal.constant(0.0, debugLabel: "beats");
final _drawn = Signal.constant(0, debugLabel: "drawn");
final _left = Signal<Duration?>.constant(null, debugLabel: "left");

class _Talk extends Slide {
  const _Talk(this.id);

  @override
  final String id;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield _climb(1, 1.seconds, curve: Curves.linear);
    });
    yield ref.stage("game", (ref) sync* {
      yield* ref.countdown(60.seconds, signal: _left);
      ref.set(_drawn, random.nextInt(1 << 30));
      yield fork(ref.loop("beat", (_) => [_beats(1, 700.ms, from: 0)]));
      yield _climb(2, 4.seconds, curve: Curves.linear);
      ref.set(_drawn, random.nextInt(1 << 30));
    });
    yield ref.stage("end", (ref) sync* {
      yield _climb(3, 1.seconds, curve: Curves.linear);
    });
  }
}

class _Still extends Slide {
  const _Still();

  @override
  String get id => "Still";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("still", (ref) sync* {});
  }
}

class _Recording extends _Talk {
  const _Recording() : super("Recording");

  @override
  ReviewAdvance get reviewAdvance => ReviewAdvance.replay;
}

Presentor _presentor({Slide first = const _Talk("First")}) {
  final presentor = Presentor(
    signals: Signals(),
    slides: [first, const _Talk("Second"), const _Talk("Third")],
  );
  addTearDown(presentor.dispose);
  return presentor;
}

extension on Presentor {
  T read<T>(Signal<T> signal) => signals.read(signal);

  void playFor(Duration time) {
    final end = elapsed + time;
    while (elapsed < end) {
      final next = elapsed + 20.ms;
      tick(next < end ? next : end);
    }
  }

  /// Stands a second into the game of the second slide.
  void enterGame() {
    jumpTo(const PresentationPosition(1));
    playFor(100.ms);
    nextStage();
    playFor(1.seconds);
  }
}

void main() {
  group("Reviewing something earlier", () {
    test(
      "a deck replay default reaches the player and survives a studio copy",
      () {
        const deck = Deck(
          title: "Review",
          slides: [_Talk("First"), _Talk("Second")],
          reviewAdvance: ReviewAdvance.replay,
        );
        final played = deck.withStudio(StudioLayer.none);
        final show = Presentor(
          signals: Signals(),
          slides: played.slides,
          reviewAdvance: played.reviewAdvance,
        );
        addTearDown(show.dispose);
        show
          ..tick(Duration.zero)
          ..enterGame()
          ..previousStage()
          ..nextStage()
          ..playFor(20.ms);
        expect(
          show.stageTime,
          lessThan(100.ms),
          reason: "Forward should replay when a slide inherits the deck policy",
        );
      },
    );

    test(
      "advancing can replay a stage while an explicit return still resumes it",
      () {
        final presentor = _presentor(first: const _Recording().withId("Intro"))
          ..tick(Duration.zero)
          ..playFor(2.seconds)
          ..nextStage()
          ..playFor(2.seconds);
        final time = presentor.stageTime;
        final cues = <String>[];
        presentor
          ..listen((event) {
            if (event case PresentationCue(:final cue, isReview: false)) {
              cues.add(cue.key);
            }
          })
          ..previousStage()
          ..returnToLive();
        expect(
          presentor.stageTime,
          time,
          reason: "An explicit return should resume the saved moment",
        );
        presentor
          ..previousStage()
          ..nextStage()
          ..playFor(20.ms);
        expect(
          presentor.parked.value,
          isNull,
          reason: "Replay should end the review",
        );
        expect(
          presentor.position.value,
          const PresentationPosition(0, 1),
          reason: "Replay starts the parked stage even within a slide",
        );
        expect(
          presentor.read(_left),
          60.seconds,
          reason: "A replay should reset the countdown",
        );
        expect(cues, [
          "Intro/game",
        ], reason: "Only the new visit should tell its cue");
      },
    );

    test("parks the live stage and returns to the exact moment", () {
      final presentor = _presentor(first: const _Still())..enterGame();
      final climb = presentor.read(_climb);
      final time = presentor.stageTime;
      final left = presentor.read(_left);

      presentor.previousStage();
      expect(
        presentor.parked.value,
        const PresentationPosition(1, 1),
        reason: "Going back should tell where the live visit is parked",
      );
      expect(
        presentor.read(_left),
        isNull,
        reason: "The stage before the countdown should show none",
      );

      presentor
        ..playFor(30.seconds)
        ..nextStage();
      expect(
        presentor.parked.value,
        isNull,
        reason: "Moving on should end the review",
      );
      expect(
        presentor.position.value,
        const PresentationPosition(1, 1),
        reason: "Moving on should come back to the parked stage",
      );
      expect(
        presentor.read(_climb),
        climb,
        reason: "A move under way should stand where it was left",
      );
      expect(
        presentor.stageTime,
        time,
        reason: "The stage should not have aged during the review",
      );
      expect(
        presentor.read(_left),
        left,
        reason: "The countdown should stand still while parked",
      );
    });

    test("goes on with what was pending as if nothing happened", () {
      final straight = _presentor()
        ..enterGame()
        ..playFor(5.seconds);
      final detour = _presentor()
        ..enterGame()
        ..previousStage()
        ..previousStage()
        ..playFor(12.seconds)
        ..returnToLive()
        ..playFor(5.seconds);

      for (final signal in [_climb, _beats, _drawn, _left]) {
        expect(
          detour.read(signal),
          straight.read(signal),
          reason: "${signal.debugLabel} should not notice the review",
        );
      }
    });

    test("walks through earlier stages until it reaches the live one", () {
      final presentor = _presentor()
        ..enterGame()
        ..previousStage()
        ..previousStage();
      expect(
        presentor.position.value,
        const PresentationPosition(0, 2),
        reason: "Going back twice should show the end of the slide before",
      );

      presentor
        ..nextStage()
        ..playFor(3.seconds);
      expect(
        presentor.position.value,
        const PresentationPosition(1),
        reason: "The review should enter the slide again",
      );
      expect(
        presentor.parked.value,
        const PresentationPosition(1, 1),
        reason: "The live stage lies further on, so it stays parked",
      );

      presentor.nextStage();
      expect(
        presentor.parked.value,
        isNull,
        reason: "The next step is the live stage",
      );
    });

    test("tells no cues", () {
      final presentor = _presentor()..enterGame();
      final cues = <String>[];
      presentor
        ..listen((event) {
          if (event case PresentationCue(:final cue, isReview: false)) {
            cues.add(cue.key);
          }
        })
        ..previousStage()
        ..previousStage()
        ..nextStage()
        ..playFor(3.seconds);
      expect(
        cues,
        isEmpty,
        reason: "A review should not play the sounds of the past again",
      );
    });

    test("skipping back a slide can be returned from", () {
      final presentor = _presentor()..enterGame();
      final climb = presentor.read(_climb);
      presentor
        ..skipToPreviousSlide()
        ..playFor(2.seconds)
        ..skipToNextSlide();
      expect(
        presentor.position.value,
        const PresentationPosition(1),
        reason: "Skipping on should stay a review before the live stage",
      );
      presentor.skipToNextSlide();
      expect(
        presentor.position.value,
        const PresentationPosition(1, 1),
        reason: "Skipping past the live stage should return to it",
      );
      expect(
        presentor.read(_climb),
        climb,
        reason: "The live stage should be as it was left",
      );
    });

    test("does nothing at the start of the deck", () {
      final presentor = _presentor()..previousStage();
      expect(
        presentor.parked.value,
        isNull,
        reason: "There is nothing earlier to review",
      );
    });

    test("time spent resting belongs to the visit that rested", () {
      final presentor = _presentor(first: const _Still())..enterGame();
      final left = presentor.read(_left)!;
      presentor.previousSlide();
      final deadline = presentor.elapsed + 2.seconds;
      while (presentor.awake.value && presentor.elapsed < deadline) {
        presentor.playFor(20.ms);
      }
      expect(
        presentor.awake.value,
        isFalse,
        reason: "A still slide in review must let the presentation rest",
      );
      final rested = presentor.elapsed + 40.seconds;
      presentor
        ..returnToLive()
        ..tick(rested);
      expect(
        presentor.read(_left),
        left,
        reason: "A review that rested should not run the countdown down",
      );
    });
  });

  test("a jump leaves the parked visit for good", () {
    final presentor = _presentor()
      ..enterGame()
      ..previousStage()
      ..jumpTo(const PresentationPosition(2));
    expect(
      presentor.parked.value,
      isNull,
      reason: "A jump should not keep a way back",
    );
    presentor.returnToLive();
    expect(
      presentor.position.value,
      const PresentationPosition(2),
      reason: "Returning without a parked visit should do nothing",
    );
  });

  group("Restarting", () {
    test("plays the stage anew with a new countdown and its cues", () {
      final presentor = _presentor()
        ..enterGame()
        ..playFor(10.seconds);
      final cues = <String>[];
      presentor
        ..listen((event) {
          if (event case PresentationCue(:final cue, isReview: false)) {
            cues.add(cue.key);
          }
        })
        ..restartStage()
        ..playFor(20.ms);
      expect(
        presentor.position.value,
        const PresentationPosition(1, 1),
        reason: "Restarting should stay on the stage",
      );
      expect(
        presentor.read(_climb),
        lessThan(1.1),
        reason: "The move of the stage should play from its start",
      );
      expect(
        presentor.read(_left),
        60.seconds,
        reason: "A new visit should count down from the start",
      );
      expect(cues, [
        "Second/game",
      ], reason: "The stage should be told as if next was pressed for it");
    });

    test("in a review makes the reviewed stage the live one", () {
      final presentor = _presentor(first: const _Still())
        ..enterGame()
        ..previousStage()
        ..restartStage();
      expect(
        presentor.parked.value,
        isNull,
        reason: "Restarting should leave the parked visit",
      );
      expect(
        presentor.position.value,
        const PresentationPosition(1),
        reason: "The reviewed stage should be shown",
      );
      expect(
        presentor.read(_climb),
        lessThan(1),
        reason: "The reviewed stage should play from its start",
      );
    });
  });
}
