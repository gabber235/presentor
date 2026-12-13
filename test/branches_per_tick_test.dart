import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _raised = Signal.constant(0, debugLabel: "raised");
final _frames = Signal.constant(0, debugLabel: "frames");

/// Counts one frame each time it is applied.
class _CountFrame extends FramePerformer {
  const _CountFrame();

  @override
  void apply(AnimationRef ref) => ref.update(_frames, (frames) => frames + 1);
}

/// A branch of [count] bare frames, one per tick.
class _Frames extends Choreographer {
  const _Frames(this.count);
  final int count;

  @override
  Performer generate(AnimationRef ref) => SequencePerformerFactory(
    performers: [for (var i = 0; i < count; i++) const _CountFrame()],
  );
}

/// A wait for [_raised], as a branch of `ref.all`.
class _UntilRaised extends Choreographer {
  const _UntilRaised();

  @override
  Performer generate(AnimationRef ref) =>
      ref.waitUntil(() => ref.read(_raised) > 0);
}

/// The ways to play branches at once: `ref.all` and `ref.stagger`.
final _together =
    <String, Performer Function(AnimationRef, List<Choreographer>)>{
      "all": (ref, branches) => ref.all(branches),
      "stagger": (ref, branches) =>
          ref.stagger(branches, stagger: Duration.zero),
    };

extension on AnimationHarness {
  /// How many frames each of ten ticks of 10 ms applied.
  List<int> framesPerTick() {
    final perTick = <int>[];
    var before = read(_frames);
    for (var tick = 0; tick < 10; tick++) {
      this.tick(const Duration(milliseconds: 10));
      final now = read(_frames);
      perTick.add(now - before);
      before = now;
    }
    return perTick;
  }
}

void main() {
  for (final MapEntry(key: name, value: together) in _together.entries) {
    group("Branches played with $name", () {
      test("a timed sibling that ends does not step frames twice", () {
        final harness = AnimationHarness((ref) sync* {
          yield* ref.stage("one", (ref) sync* {
            yield* together(ref, [
              Choreographer.wait(45.ms),
              const _Frames(20),
            ]).performers;
          });
        })..tick();

        expect(
          harness.framesPerTick(),
          everyElement(equals(1)),
          reason:
              "A branch of bare frames takes one frame per tick, also in "
              "the tick in which the timed branch next to it ends",
        );
      });

      test("a wait that another thread ends does not step frames twice", () {
        final harness = AnimationHarness((ref) sync* {
          yield* ref.stage("one", (ref) sync* {
            // A thread next to the script raises the flag after 50 ms, in
            // its turn after the script's.
            yield SequencePerformerFactory(
              performers: () sync* {
                yield* ref.waitFor(50.ms);
                ref.set(_raised, 1);
                yield* ref.waitFor(1.seconds);
              }(),
            );
            yield* together(ref, const [
              _UntilRaised(),
              _Frames(20),
            ]).performers;
          });
        })..tick();

        final perTick = harness.framesPerTick();
        expect(
          harness.read(_raised),
          equals(1),
          reason: "The thread next to the script should have raised the flag",
        );
        expect(
          perTick,
          everyElement(equals(1)),
          reason:
              "A branch of bare frames takes one frame per tick, also in "
              "the tick in which the wait next to it ends",
        );
      });
    });
  }
}
