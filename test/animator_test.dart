import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart" show frameOf;

void main() {
  group("Animator", () {
    late Signals signals;
    late AnimationRef ref;

    setUp(() {
      signals = Signals();
    });

    group("Initialization", () {
      test("should initialize with generator function", () {
        final animator = Animator((ref) sync* {
          yield nextFrame;
        });

        expect(
          animator.stage,
          equals(0),
          reason: "Animator should initialize with stage 0",
        );
        expect(
          animator.elapsed,
          equals(Duration.zero),
          reason: "Animator should initialize with zero elapsed time",
        );
      });
    });

    group("Basic Animation Execution", () {
      test("should execute an empty script and finish", () {
        final animator = Animator((ref) sync* {});
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        final result = animator.tick(ref, 16.ms);

        expect(
          result,
          isA<Finished>(),
          reason: "Empty animation should finish immediately",
        );
      });

      test("should execute a single frame", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield frameOf(signal, 42);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 16.ms);

        expect(
          result,
          isA<Running>(),
          reason: "Animation should be running after the first frame",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should have value set by the frame",
        );

        result = animator.tick(ref, 16.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after second tick",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should retain value after animation finishes",
        );
      });

      test("should wait at the end of a stage", () {
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {});
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        final result = animator.tick(ref, 16.ms);

        expect(
          result,
          isA<Waiting>(),
          reason: "Animation should wait at the end of the stage",
        );
      });

      test("should execute multiple frames in sequence", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield frameOf(signal1, 10);
          yield frameOf(signal2, 20);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 16.ms);
        expect(
          result,
          isA<Running>(),
          reason: "Animation should be running after first frame",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should be set by first frame",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Running>(),
          reason: "Animation should still be running after second frame",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should be set by second frame",
        );

        result = animator.tick(ref, 48.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after all frames complete",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should retain value after completion",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should retain value after completion",
        );
      });

      test("should play frames in parallel", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield [frameOf(signal1, 10), frameOf(signal2, 20)].all();
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 16.ms);

        expect(
          result,
          isA<Running>(),
          reason: "Animation should be running during parallel frames",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should be set by parallel frame",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should be set by parallel frame",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after parallel frames complete",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should retain value after parallel completion",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should retain value after parallel completion",
        );
      });
    });

    group("Time Management", () {
      test("should accumulate elapsed time", () {
        final animator = Animator((ref) sync* {
          yield nextFrame;
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.tick(ref, 16.ms);
        expect(
          animator.elapsed,
          equals(16.ms),
          reason: "Animator time should accumulate first tick duration",
        );

        animator.tick(ref, 16.ms);
        expect(
          animator.elapsed,
          equals(32.ms),
          reason: "Animator time should accumulate total elapsed time",
        );
      });
    });

    group("Stage Management", () {
      test("the stage resumes before a fork waiting on the same signal", () {
        final gate = Signal.constant(0.0);
        final level = Signal.constant(0.0);
        final animator = Animator((ref) sync* {
          yield ref.stage("start", (ref) sync* {
            yield fork(gate(1, 500.ms));
            yield fork(
              [
                waitUntil((read) => read(gate) >= 1),
                level(1, 900.ms),
              ].sequence(),
            );
          });
          yield ref.stage("continue", (ref) sync* {
            yield waitUntil((read) => read(gate) >= 1);
            ref.set(level, 1.0);
            yield wait(2.seconds);
          });
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );
        animator
          ..tick(ref, Duration.zero)
          ..tick(ref, 100.ms)
          ..nextStage(ref)
          ..tick(ref, 400.ms)
          ..tick(ref, 100.ms);
        expect(
          signals.read(level),
          1.0,
          reason:
              "A background tween must start from the level set by the stage after an early advance",
        );
      });

      test("should advance stage when animation is waiting", () {
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {});
          yield nextFrame;
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.tick(ref, 16.ms);
        expect(
          animator.stage,
          equals(0),
          reason: "Animator should start at stage 0",
        );

        final changed = animator.nextStage(ref);
        expect(
          changed,
          isTrue,
          reason: "Moving to next stage should return true when successful",
        );
        expect(
          animator.stage,
          equals(1),
          reason: "Animator should advance to stage 1",
        );
      });

      test("should not advance stage when animation is finished", () {
        final animator = Animator((ref) sync* {});
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.tick(ref, 16.ms);

        final changed = animator.nextStage(ref);
        expect(
          changed,
          isFalse,
          reason:
              "Moving to next stage should return false when no more stages available",
        );
      });

      test("should go back to previous stage", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield frameOf(signal, 10);
          });
          yield frameOf(signal, 20);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..nextStage(ref);
        expect(
          animator.stage,
          equals(1),
          reason: "Animator should be at stage 1 after advancing",
        );
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should have value from stage 1",
        );

        final changed = animator.previousStage(ref);
        expect(
          changed,
          isTrue,
          reason: "Moving to previous stage should return true when successful",
        );
        expect(
          animator.stage,
          equals(0),
          reason: "Animator should return to stage 0",
        );
        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should have value from stage 0",
        );
      });

      test("should not go back from first stage", () {
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {});
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        final changed = animator.previousStage(ref);
        expect(
          changed,
          isFalse,
          reason:
              "Moving to previous stage should return false when already at first stage",
        );
        expect(
          animator.stage,
          equals(0),
          reason: "Animator should remain at stage 0",
        );
      });
    });

    group("Signal State Management", () {
      test("should restore signals when going to previous stage", () {
        final signal = Signal.constant(0);
        signals.set(signal, 5);

        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield frameOf(signal, 10);
          });
          yield frameOf(signal, 20);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..nextStage(ref);
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should have value from advanced stage",
        );

        animator.previousStage(ref);
        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should be restored to previous stage value",
        );
      });

      test("should preserve starting signals across multiple stage changes", () {
        final signal = Signal.constant(0);
        signals.set(signal, 100);

        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield frameOf(signal, 10);
          });
          yield ref.stage("two", (ref) sync* {
            yield frameOf(signal, 20);
          });
          yield frameOf(signal, 30);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..nextStage(ref)
          ..nextStage(ref);
        expect(
          signals.read(signal),
          equals(30),
          reason: "Signal should have value from final stage",
        );

        animator.previousStage(ref);
        expect(
          signals.read(signal),
          equals(20),
          reason:
              "Signal should have value from middle stage after stepping back",
        );
        animator.previousStage(ref);
        expect(
          signals.read(signal),
          equals(10),
          reason:
              "Signal should have value from first stage after stepping back twice",
        );
      });
    });

    group("Fast Forward", () {
      test("should fast forward through running animation", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield frameOf(signal, 10);
          yield frameOf(signal, 20);
          yield frameOf(signal, 30);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.finishStage(ref);
        final result = animator.tick(ref, Duration.zero);

        expect(
          result,
          isA<Finished>(),
          reason: "Fast forward should finish animation immediately",
        );
        expect(
          signals.read(signal),
          equals(30),
          reason: "Signal should have final value after fast forward",
        );
      });

      test("should fast forward to waiting state", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield frameOf(signal, 10);
          });
          yield frameOf(signal, 20);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.finishStage(ref);
        final result = animator.tick(ref, Duration.zero);

        expect(
          result,
          isA<Waiting>(),
          reason: "Fast forward should wait at the end of the stage",
        );
        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should have value up to waiting point",
        );
      });

      test("should handle empty animation in fast forward", () {
        final animator = Animator((ref) sync* {});
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.finishStage(ref);
        final result = animator.tick(ref, Duration.zero);

        expect(
          result,
          isA<Finished>(),
          reason: "Fast forward should finish empty animation immediately",
        );
      });
    });

    group("Forks", () {
      test("starting a thread before each move costs the script no frames", () {
        final moving = Signal.constant(0.0);
        final beside = Signal.constant(0.0);
        Duration lengthAt(Duration frame) {
          final animator = Animator((ref) sync* {
            yield ref.stage("one", (ref) sync* {
              for (var round = 0; round < 30; round++) {
                yield fork(beside(1, 300.ms));
                yield moving(1, 100.ms);
              }
            });
          });
          final local = Signals();
          return animator.finishStage(
            AnimationRef(
              scope: "",
              signals: local,
              presentor: MockPresentor(local),
              animator: animator,
            ),
            frame: frame,
          );
        }

        expect(lengthAt(1.ms), const Duration(seconds: 3));
        expect(
          lengthAt(const Duration(microseconds: 16667)),
          lessThanOrEqualTo(const Duration(milliseconds: 3017)),
        );
      });

      test("a thread may start threads of its own", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield fork(
              ref.loop("outer", (ref) sync* {
                yield fork(
                  ref.loop("inner", (ref) sync* {
                    yield fork(frameOf(signal, 7));
                  }, times: 1),
                );
                yield wait(10.ms);
              }, times: 3),
            );
          });
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        for (var frame = 1; frame <= 5; frame++) {
          animator.tick(ref, 16.ms);
        }
        expect(signals.read(signal), 7);
      });

      test("should play a fork beside the script", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield ref.stage("one", (ref) sync* {
            yield fork([frameOf(signal, 10), frameOf(signal, 20)].sequence());
          });
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 16.ms);
        expect(
          result,
          isA<Waiting>(),
          reason: "Starting the fork takes no time, so the script waits",
        );
        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should have value from first frame",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Waiting>(),
          reason: "Animation should be waiting at the end of the stage",
        );
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should have value from the last frame of the fork",
        );

        result = animator.tick(ref, 48.ms);
        expect(
          result,
          isA<Waiting>(),
          reason: "Animation should still be waiting at the end of the stage",
        );
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should retain value while waiting",
        );
      });

      test("should cancel a fork", () {
        final signal = Signal.constant(0);
        final script = [frameOf(signal, 10), frameOf(signal, 20)].sequence();
        final animator = Animator((ref) sync* {
          yield fork(script);
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..cancel(script);

        final result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Finished>(),
          reason:
              "Animation should finish when ticking past the cancelled fork",
        );
        expect(
          signals.read(signal),
          equals(10),
          reason: "The cancelled fork should not reach its second frame",
        );
      });

      test("should keep what a finished fork wrote", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield fork(frameOf(signal, 10));
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..tick(ref, 32.ms)
          ..tick(ref, 48.ms);

        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should keep the value after the fork finished",
        );
      });
    });

    group("Complex Animation Sequences", () {
      test("should handle a fork inside a parallel", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield [frameOf(signal1, 5), fork(frameOf(signal2, 10))].all();
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.tick(ref, 16.ms);
        expect(
          signals.read(signal1),
          equals(5),
          reason: "First signal should be set during first tick",
        );

        animator.tick(ref, 32.ms);
        expect(
          signals.read(signal2),
          equals(10),
          reason: "Second signal should be set during second tick",
        );
      });

      test("should handle multiple concurrent forks", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield fork(frameOf(signal1, 10));
          yield fork(frameOf(signal2, 20));
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 16.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Starting both forks takes no time",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "The first fork plays in the tick it starts",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "The second fork starts in the same tick and plays too",
        );

        result = animator.tick(ref, 16.ms);
        expect(result, isA<Finished>());
        expect(signals.read(signal1), equals(10));
        expect(signals.read(signal2), equals(20));
      });
    });

    group("Error Handling", () {
      test("should handle exceptions in animation generator", () {
        final animator = Animator((ref) sync* {
          throw Exception("Test exception");
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        expect(
          () => animator.tick(ref, 16.ms),
          throwsException,
          reason: "Animation should throw exception from generator function",
        );
      });

      test("should handle exceptions in a script it plays", () {
        final animator = Animator((ref) sync* {
          yield contextual(
            (_) => throw Exception("Test exception from a script"),
          );
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        expect(
          () => animator.tick(ref, 16.ms),
          throwsException,
          reason: "Animation should throw exception from the script",
        );
      });
    });

    group("Edge Cases", () {
      test("should handle an empty parallel", () {
        final animator = Animator((ref) sync* {
          yield const <Script>[].all();
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        expect(
          animator.tick(ref, 16.ms),
          isA<Finished>(),
          reason: "A parallel without branches should take no time",
        );
      });

      test("should handle zero duration ticks", () {
        final animator = Animator((ref) sync* {
          yield nextFrame;
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, Duration.zero);
        expect(
          result,
          isA<Running>(),
          reason: "Animation should handle zero duration tick",
        );
        result = animator.tick(ref, Duration.zero);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish with zero duration ticks",
        );
      });

      test("should handle very large time deltas", () {
        final animator = Animator((ref) sync* {
          yield nextFrame;
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        var result = animator.tick(ref, 1.days);
        expect(
          result,
          isA<Running>(),
          reason: "Animation should handle large duration tick",
        );
        expect(
          animator.elapsed,
          equals(1.days),
          reason: "Animator time should track large duration",
        );
        result = animator.tick(ref, 1.days);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish with large duration ticks",
        );
      });
    });
  });

  group("Elapsed time", () {
    test("follows a seek", () {
      final signals = Signals();
      final animator = Animator((ref) sync* {
        yield wait(10.seconds);
      });
      final ref = AnimationRef(
        scope: "",
        signals: signals,
        presentor: MockPresentor(signals),
        animator: animator,
      );
      animator.seek(ref, stage: 0, time: 5.seconds);
      expect(
        animator.elapsed,
        equals(5.seconds),
        reason: "Seeking should put the animator at the time it was given",
      );
    });
  });
}

class MockPresentor extends Presentor {
  MockPresentor(Signals signals)
    : super(signals: signals, slides: [MockSlide()]);
}

class MockSlide extends Slide {
  @override
  String get id => "MockSlide";

  @override
  Widget build(BuildContext context) => Container();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {}
}
