import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

final _x = Signal.constant(0.0, debugLabel: "x");
final _y = Signal.constant(0.0, debugLabel: "y");
const _step = Duration(milliseconds: 300);

/// Where [_x] should be [time] after a chain of 300 ms linear steps from 0
/// to 1, 2 and 3 started.
double _ideal(Duration time) =>
    (time.inMicroseconds / _step.inMicroseconds).clamp(0, 3).toDouble();

/// Three steps in one choreography.
Iterable<Performer> _chained(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_x(1, _step, curve: Curves.linear).to(2).to(3));
  });
}

/// Three steps on lines of their own.
Iterable<Performer> _separate(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_x(1, _step, curve: Curves.linear));
    yield* ref(_x(2, _step, curve: Curves.linear));
    yield* ref(_x(3, _step, curve: Curves.linear));
  });
}

/// Three steps with instant sets of another signal between them.
Iterable<Performer> _withSets(AnimationRef ref) sync* {
  yield* ref.stage("one", (ref) sync* {
    yield* ref(_x(1, _step, curve: Curves.linear));
    yield* ref(_y.set(1));
    yield* ref(_y.set(2));
    yield* ref(_x(2, _step, curve: Curves.linear));
    yield* ref(_y.set(3));
    yield* ref(_x(3, _step, curve: Curves.linear));
  });
}

/// Sets [_y] to how often it was generated.
class _CountingSet extends Choreographer {
  int generated = 0;

  @override
  Performer generate(AnimationRef ref) =>
      _y.set((++generated).toDouble()).generate(ref);
}

/// How a chain played at a frame rate compares with where it should be.
typedef _Playback = ({Duration end, double worstError});

extension on AnimationHarness {
  /// Plays the script in frames of [frame] until it waits, and records when
  /// it ended and how far [_x] was off its ideal place on the worst frame.
  _Playback playChain({Duration frame = const Duration(milliseconds: 16)}) {
    var time = Duration.zero;
    var worstError = 0.0;
    var result = tick();
    while (result is Running) {
      time += frame;
      result = tick(frame);
      final error = (read(_x) - _ideal(time)).abs();
      if (error > worstError) worstError = error;
    }
    return (end: time, worstError: worstError);
  }
}

void main() {
  for (final (name, script) in [
    ("in one choreography", _chained),
    ("on lines of their own", _separate),
    ("with instant sets between them", _withSets),
  ]) {
    test("three steps $name end on the frame after 900 ms", () {
      final playback = AnimationHarness(script).playChain();

      // Shown with `flutter test test/chained_timing_test.dart`.
      debugPrint(
        "$name: ends at ${playback.end.inMilliseconds} ms, "
        "worst frame off by ${playback.worstError.toStringAsFixed(3)}",
      );
      expect(
        playback.end,
        const Duration(milliseconds: 912),
        reason: "The chain should wait on the first frame after it ended",
      );
      expect(
        playback.worstError,
        lessThan(1e-9),
        reason: "Every frame should show where the chain is at that time",
      );
    });
  }

  for (final (name, script) in [
    ("in one choreography", _chained),
    ("on lines of their own", _separate),
    ("with instant sets between them", _withSets),
  ]) {
    test("skipping three steps $name ends where playing them does", () {
      final played = AnimationHarness(script)..playChain();
      final skipped = AnimationHarness(script);
      skipped.animator.skipTo(skipped.ref, 0);

      expect(skipped.read(_x), played.read(_x));
      expect(skipped.read(_y), played.read(_y));
    });
  }

  test("a loop of steps that take no time does not hold up a tick", () {
    final counting = _CountingSet();
    AnimationHarness((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield ref.loop("count", () => counting);
      });
    }).tick();

    expect(
      counting.generated,
      inInclusiveRange(2, 1000),
      reason: "Sets should play on within the tick, up to a limit",
    );
  });

  test("bare frames a script yields still take one frame each", () {
    final harness = AnimationHarness((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        for (var frame = 1; frame <= 3; frame++) {
          yield SignalFrame.constant(_x, frame.toDouble());
        }
        yield const EmptyPerformer();
        yield* ref(_y.set(1));
      });
    });

    final seen = <(double, double)>[];
    var result = harness.tick();
    seen.add((harness.read(_x), harness.read(_y)));
    while (result is Running) {
      result = harness.tick(16.ms);
      seen.add((harness.read(_x), harness.read(_y)));
    }

    expect(seen, [
      (1.0, 0.0),
      (2.0, 0.0),
      (3.0, 0.0),
      (3.0, 0.0),
      (3.0, 1.0),
    ], reason: "Each bare yield is one frame; the set after them is not");
  });
}
