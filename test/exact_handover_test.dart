import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

import "_test_helpers.dart";

/// The frame rates a hand over has to be exact at: 1000, 60 and 24 frames
/// per second.
const _frames = {
  "1000 fps": Duration(milliseconds: 1),
  "60 fps": Duration(microseconds: 16667),
  "24 fps": Duration(microseconds: 41667),
};

final _go = Signal.constant(0, debugLabel: "go");
final _landed = Signal.constant(0, debugLabel: "landed");
final _x = Signal.constant(0.0, debugLabel: "x");
final _y = Signal.constant(0.0, debugLabel: "y");
final _z = Signal.constant(0.0, debugLabel: "z");
final _clock = ClockSignal(debugLabel: "hand over clock");

/// The moments a script noted with [_Note.note], in the order it did.
final _moments = Signal.constant(const <Duration>[], debugLabel: "moments");

extension _Note on AnimationRef {
  /// Notes the moment the script has got to: where its next step starts.
  void note() => update(
    _moments,
    (moments) => [...moments, animator.animatorTime.nextStart],
  );
}

BoxActor _actor(String name, AnimationGenerator behaviour) => BoxActor(
  name,
  const Place.rect(Rect.fromLTWH(0, 0, 10, 10)),
  (context) => const SizedBox(),
  behaviour: behaviour,
);

/// Moves for 250 ms the moment it comes on stage, then says it landed.
final _mover = _actor("mover", (ref) sync* {
  yield* ref(_x(1, 250.ms));
  ref.set(_landed, 1);
});

/// Moves for 170 ms every time [_go] is raised, then says it landed.
final _follower = _actor("follower", (ref) sync* {
  while (true) {
    final seen = ref.read(_go);
    yield* ref.waitUntil(() => ref.read(_go) > seen);
    yield* ref(_x(ref.read(_go).toDouble(), 170.ms));
    ref.update(_landed, (landed) => landed + 1);
  }
});

/// Rests for ten seconds unless [_go] is raised, then moves for 250 ms.
final _rester = _actor("rester", (ref) sync* {
  yield* ref.waitFor(10.seconds, unless: () => ref.read(_go) > 0);
  yield* ref(_x(1, 250.ms));
  ref.note();
});

/// Raises [_landed] for 5 ms, 100 ms after it came on stage.
final _blinker = _actor("blinker", (ref) sync* {
  yield* ref.waitFor(100.ms);
  ref.set(_landed, 1);
  yield* ref.waitFor(5.ms);
  ref.set(_landed, 0);
  yield* ref.waitFor(10.seconds);
});

extension on AnimationHarness {
  /// Plays the script in frames of [frame] until it waits for input, and
  /// returns the moments it noted.
  List<Duration> play(Duration frame) {
    var result = tick();
    for (var ticks = 0; result is Running; ticks++) {
      if (ticks > 60000) fail("The script never came to rest");
      result = tick(frame);
    }
    expect(result, isA<Waiting>());
    return read(_moments);
  }

  /// Plays [time] on in frames of [frame].
  void playOn(Duration time, Duration frame) {
    for (var played = Duration.zero; played < time; played += frame) {
      tick(frame);
    }
  }
}

/// The moments [script] notes when it is played at every frame rate.
Map<String, List<Duration>> _play(AnimationGenerator script) => {
  for (final MapEntry(key: rate, value: frame) in _frames.entries)
    rate: AnimationHarness(script).play(frame),
};

void main() {
  test("a script that waits for a move of an actor goes on where it ended", () {
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(_mover.fadeIn(duration: Duration.zero));
        yield* ref.waitUntil(() => ref.read(_landed) > 0);
        ref.note();
        yield* ref(_y(1, 250.ms));
        ref.note();
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [250.ms, 500.ms],
        reason:
            "At $rate the wait should end when the 250 ms move of the "
            "actor did, and the 250 ms after it at 500 ms",
      );
    }
  });

  test("an actor that waits for a script goes on where the script set it", () {
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(_rester.fadeIn(duration: Duration.zero));
        yield* ref(_y(1, 250.ms));
        ref.set(_go, 1);
        yield* ref.waitUntil(() => ref.read(_moments).isNotEmpty);
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [500.ms],
        reason:
            "At $rate the rest should give way at 250 ms, when the script "
            "raised the signal, and the move after it should end at 500 ms",
      );
    }
  });

  test("a talk of many hand overs lasts as long at any frame rate", () {
    const rounds = 7;
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(_follower.fadeIn(duration: Duration.zero));
        for (var round = 1; round <= rounds; round++) {
          yield* ref(_y(round.toDouble(), 130.ms));
          ref.set(_go, round);
          yield* ref.waitUntil(() => ref.read(_landed) >= round);
          ref.note();
        }
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [for (var round = 1; round <= rounds; round++) 300.ms * round],
        reason:
            "At $rate every round of 130 ms by the script and 170 ms by "
            "the actor should take 300 ms",
      );
    }
  });

  test("an actor that comes on stage inside a tick starts at that moment", () {
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(_y(1, 130.ms));
        yield* ref(_mover.fadeIn(duration: 400.ms));
        yield* ref.waitUntil(() => ref.read(_landed) > 0);
        ref.note();
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [530.ms],
        reason:
            "At $rate the actor entered at 130 ms and moved for 250 ms "
            "while it faded in, which took until 530 ms",
      );
    }
  });

  test("a wait sees a value that only holds for part of a tick", () {
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield* ref(_blinker.fadeIn(duration: Duration.zero));
        yield* ref.waitUntil(() => ref.read(_landed) > 0);
        ref.note();
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [100.ms],
        reason:
            "At $rate the signal was raised from 100 ms to 105 ms, which "
            "the wait should not miss between two frames",
      );
    }
  });

  test("a wait for a step of a group ends when that step did", () {
    final moments = _play((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        yield ref.stagger([_x.set(1), _y.set(1)], stagger: 100.ms);
        yield ref.all([_z(1, 130.ms), _landed(1, 900.ms)]);
        yield* ref.waitUntil(() => ref.read(_y) == 1);
        ref.note();
        yield* ref.waitUntil(() => ref.read(_z) == 1);
        ref.note();
      });
    });

    for (final MapEntry(key: rate, value: noted) in moments.entries) {
      expect(
        noted,
        [100.ms, 130.ms],
        reason:
            "At $rate the second set of the stagger played at 100 ms and "
            "the short move of the group ended at 130 ms",
      );
    }
  });

  test("a wait for a clock ends at the tick in which the clock got there", () {
    const frame = Duration(microseconds: 16667);
    final noted = AnimationHarness((ref) sync* {
      yield* ref.stage("one", (ref) sync* {
        ref.set(_clock.speed, 1.0);
        yield* ref.waitUntil(() => ref.read(_clock) >= 0.1);
        ref.note();
      });
    }).play(frame);

    expect(noted, [
      frame * 6,
    ], reason: "Only a tick moves a clock, so the tick is when it got there");
  });

  test("the same ticks always play the same way", () {
    List<Object?> world() {
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref(
            [
              _follower.fadeIn(duration: Duration.zero),
              _blinker.fadeIn(duration: Duration.zero),
            ].all(),
          );
          for (var round = 1; round <= 3; round++) {
            yield* ref(_y(round.toDouble(), 130.ms));
            ref.set(_go, round);
            yield* ref.waitUntil(() => ref.read(_landed) >= round);
            ref.note();
          }
        });
      })..play(const Duration(microseconds: 16667));
      return [
        for (final signal in [_moments, _x, _y, _go, _landed])
          harness.read<Object?>(signal),
      ];
    }

    expect(world(), world());
  });

  test("two threads that keep waking each other do not hang a tick", () {
    final ping = Signal.constant(0, debugLabel: "ping");
    final pong = Signal.constant(0, debugLabel: "pong");
    final harness = AnimationHarness((ref) sync* {
      yield ref.loopScript("pong", (ref) sync* {
        yield* ref.waitUntil(() => ref.read(ping) > ref.read(pong));
        ref.set(pong, ref.read(ping));
      });
      while (true) {
        ref.update(ping, (ping) => ping + 1);
        yield* ref.waitUntil(() => ref.read(pong) == ref.read(ping));
      }
    })..tick();

    final afterOne = harness.read(pong);
    harness.playOn(100.ms, 10.ms);

    expect(
      afterOne,
      inInclusiveRange(1, 1000),
      reason: "A tick should end, however often its threads wake each other",
    );
    expect(
      harness.read(pong),
      greaterThan(afterOne),
      reason: "What a tick cut off should play on in the ticks after it",
    );
    expect(harness.animator.animatorTime.elapsed, 100.ms);
  });

  test("an actor that takes over from another in no time, next to a move "
      "that still plays, shows in the frame the other leaves", () {
    final before = _actor("before", (ref) sync* {});
    final after = _actor("after", (ref) sync* {});
    for (final MapEntry(key: rate, value: frame) in _frames.entries) {
      final harness = AnimationHarness((ref) sync* {
        yield* ref.stage("one", (ref) sync* {
          yield* ref(before.fadeIn(duration: Duration.zero));
          yield* ref(
            [
              _x(1, 900.ms),
              [
                [
                  before.leave(duration: Duration.zero),
                  after.fadeIn(duration: Duration.zero),
                ].all(),
                _y(1, 400.ms),
              ].sequence().delayed(500.ms),
            ].all(),
          );
        });
      })..tick();
      for (var played = Duration.zero; played < 1.seconds; played += frame) {
        harness.tick(frame);
        expect(
          harness.read(before.presence) + harness.read(after.presence),
          1,
          reason: "At $rate, ${played + frame} in, one of the two should show",
        );
      }
    }
  });
}
