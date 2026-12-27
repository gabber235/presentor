import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/scheduled_voice.dart";

typedef _Start = ({ClipMix mix, Duration start, Duration elapsed});

class _Engine implements VoiceEngine<String, _Start> {
  final _since = Stopwatch()..start();
  final source = Completer<String?>();
  final starts = <_Start>[];
  final alive = <_Start>{};

  @override
  Duration get clock => _since.elapsed;

  @override
  bool isClosed = false;

  @override
  Future<String?> sourceOf(PlacedClip clip) => source.future;

  @override
  _Start schedule(
    String source,
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration start,
    required Duration elapsed,
  }) {
    final started = (mix: mix, start: start, elapsed: elapsed);
    starts.add(started);
    alive.add(started);
    return started;
  }

  @override
  bool isAlive(_Start handle) => alive.contains(handle);

  @override
  void end(_Start handle, {required Duration fade}) => alive.remove(handle);
}

PlacedClip _clip(Duration length) {
  final sound = StudioSound(
    hash: "a" * 64,
    name: "sound",
    format: "wav",
    length: length,
  );
  return PlacedClip(
    StudioClip(
      id: "sound",
      key: "Talk/one",
      track: ClipTrack.sound,
      sound: TalkSound(sound),
    ),
    sound,
    "Talk/one",
    Duration.zero,
  );
}

void main() {
  ScheduledVoice<String, _Start> play(
    _Engine engine,
    Duration length, {
    bool loop = false,
  }) => ScheduledVoice(
    engine,
    _clip(length),
    part: LiveSoundPart.effects,
    delay: Duration.zero,
    loop: loop,
  );

  test(
    "a sound that may be heard late goes on from where it would be",
    () async {
      final engine = _Engine();
      final voice = play(engine, 1.seconds);
      await Future<void>.delayed(120.ms);
      expect(voice.started, isFalse, reason: "Nothing sounds yet");
      engine.source.complete("audio");
      await pumpEventQueue();
      expect(voice.started, isTrue, reason: "It sounds as soon as it may");
      expect(
        engine.starts.single.elapsed,
        greaterThanOrEqualTo(120.ms),
        reason: "Not from its start, which would be behind the slides",
      );
    },
  );

  test("a short sound that may be heard too late stays out", () async {
    final engine = _Engine();
    final voice = play(engine, 50.ms);
    await Future<void>.delayed(80.ms);
    engine.source.complete("audio");
    await pumpEventQueue();
    expect(engine.starts, isEmpty, reason: "Its moment is over");
    expect(voice.ended, isTrue, reason: "It has nothing more to play");
  });

  test("a loop starts each round where the one before it ends", () async {
    final engine = _Engine()..source.complete("audio");
    final voice = play(engine, 100.ms, loop: true);
    await Future<void>.delayed(20.ms);
    expect(
      engine.starts.length,
      greaterThan(3),
      reason: "The rounds of the next moments are ready",
    );
    for (var round = 1; round < engine.starts.length; round++) {
      expect(
        engine.starts[round].start - engine.starts[round - 1].start,
        100.ms,
        reason: "No gap before round $round",
      );
    }
    voice.stop();
    final count = engine.starts.length;
    await Future<void>.delayed(150.ms);
    expect(engine.starts, hasLength(count), reason: "No round after a stop");
    expect(engine.alive, isEmpty, reason: "All of them are let go");
  });

  test("a paused sound goes on from where it was held", () async {
    final engine = _Engine()..source.complete("audio");
    final voice = play(engine, 1.seconds);
    await Future<void>.delayed(60.ms);
    voice.pause();
    expect(engine.alive, isEmpty, reason: "It is quiet while it is held");
    await Future<void>.delayed(300.ms);
    voice.resume();
    expect(
      engine.starts.last.elapsed,
      allOf(greaterThanOrEqualTo(60.ms), lessThan(300.ms)),
      reason: "The time it was held does not count",
    );
  });
}
