import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

void main() {
  group("Presentor", () {
    late Signals signals;
    late List<TestSlide> slides;
    late Presentor presentor;

    setUp(() {
      signals = Signals();
      slides = [
        TestSlide("Slide 1"),
        TestSlide("Slide 2"),
        TestSlide("Slide 3"),
      ];
      presentor = Presentor(signals: signals, slides: slides);
    });

    group("Timers", () {
      test("stageTime counts how long the current stage played", () {
        final waiting = Presentor(
          signals: Signals(),
          slides: [
            ScriptSlide((ref) sync* {
              yield* ref.stage("one", (ref) sync* {});
              yield* ref.stage("two", (ref) sync* {});
            }),
          ],
        )..tick(Duration.zero);
        addTearDown(waiting.dispose);
        waiting
          ..nextStage()
          ..tick(const Duration(seconds: 1))
          ..tick(const Duration(milliseconds: 1300));
        expect(
          waiting.stageTime,
          const Duration(milliseconds: 300),
          reason:
              "The stage should count from the first frame after next was "
              "pressed",
        );
      });
    });

    group("Initialization", () {
      test("should initialize with first slide as current", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start with first slide index",
        );
        expect(
          presentor.currentSlide,
          equals(slides[0]),
          reason: "Presentor should start with first slide as current",
        );
      });

      test("should create animator for first slide", () {
        expect(
          presentor.animationRef.animator,
          isNotNull,
          reason: "Presentor should create animator for initial slide",
        );
      });

      test("should throw error if slides list is empty", () {
        expect(
          () => Presentor(signals: signals, slides: []),
          throwsA(isA<AssertionError>()),
        );
      });

      test("should initialize with provided signals", () {
        expect(
          presentor.signals,
          equals(signals),
          reason: "Presentor should use provided signals instance",
        );
      });
    });

    group("Slide Navigation", () {
      test("should advance to next slide", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        presentor.nextSlide();

        expect(
          presentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should advance to second slide index",
        );
        expect(
          presentor.currentSlide,
          equals(slides[1]),
          reason: "Presentor should have second slide as current",
        );
      });

      test("should handle advancing beyond last slide", () {
        presentor
          ..nextSlide()
          ..nextSlide()
          ..nextSlide();

        expect(
          presentor.currentSlideIndex,
          equals(3),
          reason: "Presentor should track index beyond available slides",
        );
        expect(
          presentor.currentSlide,
          isNull,
          reason: "Presentor should have null current slide when beyond bounds",
        );
      });

      test("should go back to previous slide", () {
        presentor.nextSlide();
        expect(
          presentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should be at second slide after advancing",
        );

        presentor.previousSlide();

        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should return to first slide index",
        );
        expect(
          presentor.currentSlide,
          equals(slides[0]),
          reason: "Presentor should have first slide as current again",
        );
      });

      test("should not go back from first slide", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        presentor.previousSlide();

        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should remain at first slide when going back",
        );
        expect(
          presentor.currentSlide,
          equals(slides[0]),
          reason: "Presentor should keep first slide as current",
        );
      });

      test("should notify listeners when changing slides", () {
        var notificationCount = 0;
        presentor
          ..addListener(() {
            notificationCount++;
          })
          ..nextSlide();

        expect(
          notificationCount,
          equals(1),
          reason: "Listeners should be notified when slide changes",
        );
      });

      test("should create new animator when advancing to next slide", () {
        final firstAnimator = presentor.animationRef.animator;

        presentor.nextSlide();

        final secondAnimator = presentor.animationRef.animator;
        expect(
          secondAnimator,
          isNot(same(firstAnimator)),
          reason: "Each slide should have its own animator instance",
        );
      });

      test("should take up the same animator after a look back", () {
        presentor.nextSlide();
        final live = presentor.animationRef.animator;
        expect(
          presentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should advance to second slide",
        );

        presentor.previousSlide();

        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should return to first slide",
        );
        presentor.nextSlide();
        expect(
          presentor.animationRef.animator,
          same(live),
          reason: "Moving on should take up the animation that was parked",
        );
      });
    });

    group("Pages on stage", () {
      List<int> pagesOnStage() => [
        for (final page in presentor.signals.read(Cast.onStage).pages)
          page.index,
      ];

      test("are the page of the current slide", () {
        expect(
          pagesOnStage(),
          isEmpty,
          reason: "The first page turns in as the first move of its script",
        );

        presentor.tick(Duration.zero);
        expect(
          pagesOnStage(),
          equals([0]),
          reason: "The first tick should turn the first page in",
        );

        presentor.nextSlide();
        expect(
          pagesOnStage(),
          equals([1]),
          reason: "The page before should leave when a slide starts",
        );
      });

      test("keep the last page once the presentation has ended", () {
        presentor
          ..nextSlide()
          ..nextSlide()
          ..nextSlide();

        expect(pagesOnStage(), equals([2]));
      });
    });

    group("Animation Reference", () {
      test("should provide animation reference with correct components", () {
        final ref = presentor.animationRef;

        expect(
          ref.signals,
          equals(signals),
          reason: "Animation reference should contain signals instance",
        );
        expect(
          ref.presentor,
          equals(presentor),
          reason: "Animation reference should contain presentor instance",
        );
        expect(
          ref.animator,
          isNotNull,
          reason: "Animation reference should contain animator instance",
        );
      });

      test("should update animation reference when slide changes", () {
        final firstRef = presentor.animationRef;

        presentor.nextSlide();

        final secondRef = presentor.animationRef;
        expect(
          secondRef.animator,
          isNot(same(firstRef.animator)),
          reason: "New slide should have different animator instance",
        );
        expect(
          secondRef.signals,
          equals(firstRef.signals),
          reason: "Animation reference should maintain same signals instance",
        );
        expect(
          secondRef.presentor,
          equals(firstRef.presentor),
          reason: "Animation reference should maintain same presentor instance",
        );
      });
    });

    group("Tick Processing", () {
      test("should update elapsed time on tick", () {
        presentor = Presentor(
          signals: signals,
          slides: [WaitingSlide("Waiting Slide")],
        );

        final initialTime = 100.ms;
        final deltaTime = 16.ms;

        presentor
          ..tick(initialTime)
          ..tick(initialTime + deltaTime);

        expect(
          presentor.signals,
          isNotNull,
          reason: "Presentor should maintain signals instance",
        );
        expect(
          presentor.animationRef.animator.animatorTime.elapsed,
          equals(Animator.onFrame(initialTime + deltaTime)),
          reason:
              "Animator should play the whole frames nearest to the time "
              "that passed",
        );
      });

      test("should keep a slide without a script", () {
        final testPresentor = Presentor(
          signals: signals,
          slides: [FinishedSlide("Finished Slide"), TestSlide("Next Slide")],
        )..tick(16.ms);

        expect(
          testPresentor.currentSlideIndex,
          equals(0),
          reason:
              "A slide without a script must stay visible until the presenter moves on",
        );

        testPresentor.nextStage();

        expect(
          testPresentor.currentSlideIndex,
          equals(1),
          reason:
              "Pressing next on a finished slide should move to the next one",
        );
      });

      test("should advance to next slide after an exit animation", () {
        final value = Signal.constant(0.0);
        final testPresentor =
            Presentor(
                signals: signals,
                slides: [
                  ScriptSlide((ref) sync* {
                    yield* ref.stage("one", (ref) sync* {});
                    yield* ref(value(1, 100.ms));
                  }),
                  TestSlide("Next Slide"),
                ],
              )
              ..tick(16.ms)
              ..nextStage()
              ..tick(50.ms);
        expect(
          testPresentor.currentSlideIndex,
          equals(0),
          reason: "The exit animation should play on the current slide",
        );

        testPresentor
          ..tick(200.ms)
          ..tick(216.ms);
        expect(
          testPresentor.currentSlideIndex,
          equals(1),
          reason: "After the exit animation the next slide should follow",
        );
      });

      test("should not advance slide for running animations", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        presentor.tick(16.ms);

        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason:
              "Presentor should not advance when animation is still running",
        );
      });

      test("should process signals on each tick", () {
        presentor = Presentor(
          signals: signals,
          slides: [WaitingSlide("Waiting Slide")],
        );
        final signal = Signal.constant(0);
        var computeCount = 0;

        signals.compute<int>(signal, (_, _) => ++computeCount);

        expect(
          signals.read(signal),
          equals(1),
          reason: "Signal should have initial computed value",
        );

        presentor.tick(16.ms);

        expect(
          signals.read(signal),
          equals(2),
          reason: "Signal should be recomputed after first tick",
        );

        presentor.tick(16.ms);

        expect(
          signals.read(signal),
          equals(3),
          reason: "Signal should be recomputed after second tick",
        );
      });
    });

    group("Stage Navigation", () {
      test("should advance to next stage within current slide", () {
        final waitingSlide = WaitingSlide("Waiting Slide");
        final stagePresentor = Presentor(
          signals: signals,
          slides: [waitingSlide, TestSlide("Next Slide")],
        );

        expect(
          stagePresentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        stagePresentor
          ..tick(16.ms)
          ..tick(32.ms);

        expect(
          stagePresentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should remain at waiting slide during ticks",
        );

        stagePresentor.nextStage();

        expect(
          stagePresentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should advance when moving to next stage",
        );
      });

      test("should advance to next slide when no more stages", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        presentor.nextStage();

        expect(
          presentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should advance to next slide when no more stages",
        );
      });

      test("should go back to previous stage within current slide", () {
        final waitingSlide = WaitingSlide("Waiting Slide");
        final stagePresentor = Presentor(
          signals: signals,
          slides: [TestSlide("First"), waitingSlide],
        )..nextSlide();
        expect(
          stagePresentor.currentSlideIndex,
          equals(1),
          reason: "Presentor should be at second slide after advancing",
        );

        stagePresentor.previousStage();

        expect(
          stagePresentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should go back to previous slide stage",
        );
      });

      test("should not go back from first slide first stage", () {
        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason: "Presentor should start at first slide",
        );

        presentor.previousStage();

        expect(
          presentor.currentSlideIndex,
          equals(0),
          reason:
              "Presentor should remain at first slide when going back from first stage",
        );
      });

      test("should notify listeners when changing stages", () {
        var notificationCount = 0;
        presentor
          ..addListener(() {
            notificationCount++;
          })
          ..nextStage();

        expect(
          notificationCount,
          greaterThan(0),
          reason: "Listeners should be notified when stage changes",
        );
      });
    });

    group("Navigation edge cases", () {
      late Signal<double> progress;
      late Presentor deck;

      setUp(() {
        progress = Signal.constant(0.0, debugLabel: "progress");
        deck = Presentor(
          signals: signals,
          slides: [
            ScriptSlide(id: "progress", (ref) sync* {
              yield* ref.stage("one", (ref) sync* {
                yield* ref(progress(1, Duration.zero));
              });
              yield* ref.stage("two", (ref) sync* {
                yield* ref(progress(2, Duration.zero));
              });
            }),
            ScriptSlide(id: "after", (ref) sync* {
              yield* ref.stage("one", (ref) sync* {});
            }),
          ],
        )..tick(16.ms);
      });

      void press(void Function() action, {int times = 1}) {
        for (var i = 0; i < times; i++) {
          action();
          deck.tick(16.ms);
        }
      }

      test("previousSlide shows the previous slide instead of bouncing", () {
        press(deck.nextStage, times: 2);
        expect(
          deck.currentSlideIndex,
          equals(1),
          reason: "Two presses should finish the first slide",
        );

        deck.previousSlide();
        for (var frame = 0; frame < 5; frame++) {
          deck.tick(16.ms * (frame + 3));
        }

        expect(
          deck.currentSlideIndex,
          equals(0),
          reason: "Going back must not immediately jump forward again",
        );
        expect(
          signals.read(progress),
          equals(2.0),
          reason: "The previous slide should be shown at its last stage",
        );
      });

      test("pressing next past the end does not need extra back presses", () {
        press(deck.nextStage, times: 6);
        expect(
          deck.currentSlideIndex,
          equals(2),
          reason: "The index should stop right after the last slide",
        );

        deck.previousStage();
        expect(
          deck.currentSlideIndex,
          equals(1),
          reason: "One back press from the end should return to the last slide",
        );
      });

      test("going back into a slide lands on its last stage", () {
        press(deck.nextStage, times: 2);
        deck.previousStage();

        expect(
          deck.currentSlideIndex,
          equals(0),
          reason: "Going back from the first stage of slide 2 enters slide 1",
        );
        expect(
          signals.read(progress),
          equals(2.0),
          reason: "Slide 1 should show its final stage",
        );

        deck.previousStage();
        expect(
          signals.read(progress),
          equals(1.0),
          reason: "Another back press should step through slide 1's stages",
        );
      });

      test("going back into a slide without a script keeps it on screen", () {
        final value = Signal.constant(0.0);
        final noStages =
            Presentor(
                signals: signals,
                slides: [
                  ScriptSlide((ref) sync* {
                    ref.set(value, 1.0);
                  }),
                  WaitingSlide("Second"),
                ],
              )
              ..tick(16.ms)
              ..nextStage()
              ..tick(32.ms);
        expect(
          noStages.currentSlideIndex,
          equals(1),
          reason: "Next should leave the slide without a script",
        );

        noStages
          ..previousStage()
          ..tick(48.ms)
          ..tick(64.ms);

        expect(
          noStages.currentSlideIndex,
          equals(0),
          reason:
              "The slide without a script must not be skipped when going back",
        );
        expect(
          signals.read(value),
          equals(1.0),
          reason: "The slide should be replayed to its end state",
        );
      });
    });

    group("Error Handling", () {
      test("should handle slides that throw exceptions", () {
        final errorSlide = ErrorSlide("Error Slide");
        final errorPresentor = Presentor(
          signals: signals,
          slides: [errorSlide],
        );

        expect(
          () => errorPresentor.tick(16.ms),
          throwsException,
          reason: "Presentor should propagate exceptions from slide animations",
        );
      });
    });

    group("Memory Management", () {
      test("should dispose of listeners properly", () {
        var notificationCount = 0;
        void listener() {
          notificationCount++;
        }

        presentor
          ..addListener(listener)
          ..nextSlide();
        expect(
          notificationCount,
          equals(1),
          reason: "Listener should be called when slide changes",
        );

        presentor
          ..removeListener(listener)
          ..nextSlide();
        expect(
          notificationCount,
          equals(1),
          reason: "Removed listener should not be called after removal",
        );
      });
    });
  });
}

class ErrorSlide extends Slide {
  ErrorSlide(this.title);

  @override
  String get id => "ErrorSlide";

  final String title;

  @override
  int get hashCode => title.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ErrorSlide &&
          runtimeType == other.runtimeType &&
          title == other.title;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    throw Exception("Test exception from slide animation");
  }

  @override
  Widget build(BuildContext context) => Container();
}

class FinishedSlide extends Slide {
  FinishedSlide(this.title);

  @override
  String get id => "FinishedSlide";

  final String title;

  @override
  int get hashCode => title.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FinishedSlide &&
          runtimeType == other.runtimeType &&
          title == other.title;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {}

  @override
  Widget build(BuildContext context) => Container();
}

class TestSlide extends Slide {
  TestSlide(this.title) : id = title;

  @override
  final String id;

  final String title;

  @override
  int get hashCode => title.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TestSlide &&
          runtimeType == other.runtimeType &&
          title == other.title;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("show", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => Container();

  @override
  String toString() => "TestSlide($title)";
}

class WaitingSlide extends Slide {
  WaitingSlide(this.title);

  @override
  String get id => "WaitingSlide";

  final String title;

  @override
  int get hashCode => title.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WaitingSlide &&
          runtimeType == other.runtimeType &&
          title == other.title;

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("one", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => Container();
}

class ScriptSlide extends Slide {
  ScriptSlide(this.script, {this.id = "ScriptSlide"});

  @override
  final String id;

  final AnimationGenerator script;

  @override
  Iterable<Performer> animation(AnimationRef ref) => script(ref);

  @override
  Widget build(BuildContext context) => Container();
}
