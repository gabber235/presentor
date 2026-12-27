import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _raised = Signal.constant(0, debugLabel: "raised");
final _frames = Signal.constant(0, debugLabel: "frames");

/// Counts one frame each time it is played, and takes that frame.
class _CountFrame extends ContextScript {
  const _CountFrame();

  @override
  Script resolve(AnimationRef ref) {
    ref.update(_frames, (frames) => frames + 1);
    return nextFrame;
  }
}

/// A branch of [count] bare frames, one per tick.
Script _bareFrames(int count) =>
    sequence([for (var i = 0; i < count; i++) const _CountFrame()]);

/// The ways to play branches at once: [parallel] and [stagger].
final _together = <String, Script Function(List<Script>)>{
  "parallel": parallel,
  "stagger": (branches) => stagger(branches, stagger: Duration.zero),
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
          yield ref.stage("one", (ref) sync* {
            yield together([wait(45.ms), _bareFrames(20)]);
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
          yield ref.stage("one", (ref) sync* {
            // A thread next to the script raises the flag after 50 ms, in
            // its turn after the script's.
            yield fork(
              steps(() sync* {
                yield wait(50.ms);
                ref.set(_raised, 1);
                yield wait(1.seconds);
              }),
            );
            yield together([
              waitUntil((read) => read(_raised) > 0),
              _bareFrames(20),
            ]);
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
