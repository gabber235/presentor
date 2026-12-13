import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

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
          yield const EmptyPerformer();
        });

        expect(
          animator.stage,
          equals(0),
          reason: "Animator should initialize with stage 0",
        );
        expect(
          animator.animatorTime.elapsed,
          equals(Duration.zero),
          reason: "Animator should initialize with zero elapsed time",
        );
      });
    });

    group("Basic Animation Execution", () {
      test("should execute empty performer and finish", () {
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

      test("should execute single frame performer", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield TestFramePerformer(signal, 42);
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
          reason:
              "Animation should be running after first frame performer tick",
        );
        expect(
          signals.read(signal),
          equals(42),
          reason: "Signal should have value set by frame performer",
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

      test("should handle waiting performer", () {
        final animator = Animator((ref) sync* {
          yield const WaitingPerformer();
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
          reason: "Animation should wait when encountering WaitingPerformer",
        );
      });

      test("should execute multiple performers in sequence", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield TestFramePerformer(signal1, 10);
          yield TestFramePerformer(signal2, 20);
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
          reason: "Animation should be running after first performer",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should be set by first performer",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Running>(),
          reason: "Animation should still be running after second performer",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should be set by second performer",
        );

        result = animator.tick(ref, 48.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after all performers complete",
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

      test("should handle multi-performer", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield MultiPerformer(
            performers: [
              TestFramePerformer(signal1, 10),
              TestFramePerformer(signal2, 20),
            ],
          );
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
          reason: "Animation should be running during parallel performers",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "First signal should be set by parallel performer",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "Second signal should be set by parallel performer",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after parallel performers complete",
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
          yield const EmptyPerformer();
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator.tick(ref, 16.ms);
        expect(
          animator.animatorTime.elapsed,
          equals(16.ms),
          reason: "Animator time should accumulate first tick duration",
        );

        animator.tick(ref, 16.ms);
        expect(
          animator.animatorTime.elapsed,
          equals(32.ms),
          reason: "Animator time should accumulate total elapsed time",
        );
      });
    });

    group("Stage Management", () {
      test("should advance stage when animation is waiting", () {
        final animator = Animator((ref) sync* {
          yield* ref.stage("one", (ref) sync* {});
          yield const EmptyPerformer();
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
          yield* ref.stage("one", (ref) sync* {
            yield TestFramePerformer(signal, 10);
          });
          yield TestFramePerformer(signal, 20);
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
          yield* ref.stage("one", (ref) sync* {});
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
          yield* ref.stage("one", (ref) sync* {
            yield TestFramePerformer(signal, 10);
          });
          yield TestFramePerformer(signal, 20);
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
          yield* ref.stage("one", (ref) sync* {
            yield TestFramePerformer(signal, 10);
          });
          yield* ref.stage("two", (ref) sync* {
            yield TestFramePerformer(signal, 20);
          });
          yield TestFramePerformer(signal, 30);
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
          yield TestFramePerformer(signal, 10);
          yield TestFramePerformer(signal, 20);
          yield TestFramePerformer(signal, 30);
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
          yield* ref.stage("one", (ref) sync* {
            yield TestFramePerformer(signal, 10);
          });
          yield TestFramePerformer(signal, 20);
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
          reason: "Fast forward should wait when encountering WaitingPerformer",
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

    group("Performer Factory Handling", () {
      test("starting a thread before each move costs the script no frames", () {
        final moving = Signal.constant(0.0);
        final beside = Signal.constant(0.0);
        Duration lengthAt(Duration frame) {
          final animator = Animator((ref) sync* {
            yield* ref.stage("one", (ref) sync* {
              for (var round = 0; round < 30; round++) {
                yield SequencePerformerFactory(
                  performers: ref(beside(1, 300.ms)),
                );
                yield* ref(moving(1, 100.ms));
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
          yield* ref.stage("one", (ref) sync* {
            yield ref.loopScript("outer", (ref) sync* {
              yield ref.loopScript("inner", (ref) sync* {
                yield TestPerformerFactory([TestFramePerformer(signal, 7)]);
              }, times: 1);
              yield* ref.waitFor(10.ms);
            }, times: 3);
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

      test("should execute performer factory", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield* ref.stage("one", (ref) sync* {
            yield TestPerformerFactory([
              TestFramePerformer(signal, 10),
              TestFramePerformer(signal, 20),
            ]);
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
          reason: "Starting the factory takes no time, so the script waits",
        );
        expect(
          signals.read(signal),
          equals(10),
          reason: "Signal should have value from first performer",
        );

        result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Waiting>(),
          reason: "Animation should be waiting at WaitingPerformer",
        );
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should have value from performer before waiting",
        );

        result = animator.tick(ref, 48.ms);
        expect(
          result,
          isA<Waiting>(),
          reason: "Animation should still be waiting at WaitingPerformer",
        );
        expect(
          signals.read(signal),
          equals(20),
          reason: "Signal should retain value while waiting",
        );
      });

      test("should cancel performer factory", () {
        final signal = Signal.constant(0);
        final factory = TestPerformerFactory([
          TestFramePerformer(signal, 10),
          TestFramePerformer(signal, 20),
        ]);
        final animator = Animator((ref) sync* {
          yield factory;
        });
        ref = AnimationRef(
          scope: "",
          signals: signals,
          presentor: MockPresentor(signals),
          animator: animator,
        );

        animator
          ..tick(ref, 16.ms)
          ..cancel(factory);

        final result = animator.tick(ref, 32.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish when ticking past waiting performer",
        );
      });

      test("should clean up finished performer factories", () {
        final signal = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield TestPerformerFactory([TestFramePerformer(signal, 10)]);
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
          reason: "Signal should be restored to original value after restore",
        );
      });
    });

    group("Complex Animation Sequences", () {
      test("should handle nested performer structures", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield MultiPerformer(
            performers: [
              TestFramePerformer(signal1, 5),
              TestPerformerFactory([TestFramePerformer(signal2, 10)]),
            ],
          );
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

      test("should handle multiple concurrent performer factories", () {
        final signal1 = Signal.constant(0);
        final signal2 = Signal.constant(0);
        final animator = Animator((ref) sync* {
          yield TestPerformerFactory([TestFramePerformer(signal1, 10)]);
          yield TestPerformerFactory([TestFramePerformer(signal2, 20)]);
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
          reason: "Starting both factories takes no time",
        );
        expect(
          signals.read(signal1),
          equals(10),
          reason: "The first factory plays in the tick it starts",
        );
        expect(
          signals.read(signal2),
          equals(20),
          reason: "The second factory starts in the same tick and plays too",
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

      test("should handle exceptions in frame performers", () {
        final animator = Animator((ref) sync* {
          yield ErrorFramePerformer();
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
          reason: "Animation should throw exception from frame performer",
        );
      });
    });

    group("Edge Cases", () {
      test("should handle empty performer list", () {
        final animator = Animator((ref) sync* {
          yield const MultiPerformer(performers: []);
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
          reason: "Animation should be running during generator execution",
        );
        result = animator.tick(ref, 16.ms);
        expect(
          result,
          isA<Finished>(),
          reason: "Animation should finish after generator completes",
        );
      });

      test("should handle zero duration ticks", () {
        final animator = Animator((ref) sync* {
          yield const EmptyPerformer();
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
          yield const EmptyPerformer();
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
          animator.animatorTime.elapsed,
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

  group("AnimatorTime", () {
    test("should initialize with zero elapsed time", () {
      final animatorTime = AnimatorTime();
      expect(
        animatorTime.elapsed,
        equals(Duration.zero),
        reason: "AnimatorTime should initialize with zero elapsed time",
      );
    });

    test("should allow elapsed time to be set", () {
      final animatorTime = AnimatorTime()..elapsed = 5.seconds;
      expect(
        animatorTime.elapsed,
        equals(5.seconds),
        reason: "AnimatorTime should allow elapsed time to be set",
      );
    });
  });
}

class TestFramePerformer extends FramePerformer {
  TestFramePerformer(this.signal, this.value);

  final Signal<int> signal;
  final int value;

  @override
  void apply(AnimationRef ref) {
    ref.set(signal, value);
  }
}

class ErrorFramePerformer extends FramePerformer {
  @override
  void apply(AnimationRef ref) {
    throw Exception("Test exception from frame performer");
  }
}

class TestPerformerFactory extends PerformerFactory {
  TestPerformerFactory(this.performers);

  final List<Performer> performers;

  @override
  Iterator<Performer> get iterator => performers.iterator;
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
  Iterable<Performer> animation(AnimationRef ref) sync* {}
}
