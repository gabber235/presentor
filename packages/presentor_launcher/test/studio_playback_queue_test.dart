import "dart:async";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_playback_queue.dart";

import "studio_talk.dart";

void main() {
  late ScreenTalk talk;

  setUp(() => talk = ScreenTalk());
  tearDown(() => talk.delete());

  test("a long effect sequence uses voices only near the playhead", () {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final mix = [
      for (var i = 999; i >= 0; i--)
        PlacedClip(clip, talk.tick, clip.key, (i * 100).ms),
    ].mixFrom(Duration.zero);
    final queue = StudioPlaybackQueue(mix);
    expect(
      queue.capacity,
      lessThan(24),
      reason: "A thousand cues need only a short window of voices",
    );
    final played = <ClipMix>[];
    var elapsed = Duration.zero;
    for (var i = 0; i < 1000; i++) {
      played.addAll(queue.take(elapsed));
      final active = played.where((p) => p.delay + p.plays > elapsed);
      expect(
        active.length,
        lessThanOrEqualTo(queue.capacity),
        reason: "No queued voice may evict another at $elapsed",
      );
      final wait = queue.refillAfter(elapsed);
      if (wait == null) break;
      elapsed += wait;
    }
    expect(
      played,
      orderedEquals(mix.reversed),
      reason: "Every cue must be scheduled once, in chronological order",
    );
  });

  test("the audio clock remains active across gaps and skips expired cues", () {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final mix = [
      for (final second in [1, 45, 80, 81, 82])
        PlacedClip(clip, talk.tick, clip.key, second.seconds),
    ].mixFrom(Duration.zero);
    final queue = StudioPlaybackQueue(mix);
    final first = queue.take(Duration.zero).toList();
    for (var wake = 0; wake < 5; wake++) {
      expect(
        queue.take(50.ms),
        isEmpty,
        reason: "A stalled device cannot consume another future voice",
      );
    }
    expect(
      first,
      orderedEquals(mix.take(2)),
      reason: "A pending voice should bridge a long gap",
    );
    expect(
      queue.refillAfter(Duration.zero),
      lessThan(45.seconds),
      reason: "The following cue must be queued before the engine goes idle",
    );
    expect(
      queue.take(80500.ms),
      orderedEquals(mix.skip(3)),
      reason: "An expired effect must not play late after a stall",
    );
    expect(
      queue.refillAfter(80500.ms),
      isNull,
      reason: "No timer is needed after the last group",
    );
  });

  test("a closing audio cache drains loads already in progress", () async {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final gate = Completer<String>();
    final cache = SoundLoads<String>(
      const AudioFolders(talk: "/talk", library: "/library"),
      prepare: (_) async => "sound.wav",
      load: (_) => gate.future,
      exists: (_) => true,
    );
    final source = cache.of(
      PlacedClip(clip, talk.tick, clip.key, Duration.zero),
    );
    final pending = cache.drain();
    gate.complete("loaded");
    await pending;
    expect(
      cache.loaded,
      ["loaded"],
      reason: "A source that arrives during close must be included in disposal",
    );
    await source;
  });

  test("a sound that does not load is loaded again once it is there", () async {
    var there = false;
    final loads = <String>[];
    final prepared = <String>[];
    const folders = AudioFolders(talk: "/talk", library: "/sounds");
    final sounds = SoundLoads<String>(
      folders,
      prepare: (placed) async {
        prepared.add(folders.pathOf(placed));
        return folders.pathOf(placed);
      },
      load: (path) async {
        loads.add(path);
        if (path.contains(talk.tick.hash) && !there) {
          throw const FileSystemException("not pulled");
        }
        return path;
      },
      exists: (path) => !path.contains(talk.voice.hash) || there,
    );
    PlacedClip placed(StudioSound sound, {int cents = 0}) => PlacedClip(
      StudioClip(
        id: sound.name,
        track: ClipTrack.sound,
        key: driftBeat,
        sound: TalkSound(sound),
      ),
      sound,
      driftBeat,
      Duration.zero,
      cents: cents,
    );

    expect(
      await sounds.of(placed(talk.voice)),
      isNull,
      reason: "a sound whose file is missing does not load",
    );
    expect(
      await sounds.of(placed(talk.tick)),
      isNull,
      reason: "a sound whose file does not load is left out",
    );
    there = true;
    expect(
      await sounds.of(placed(talk.voice)),
      "/talk/${talk.voice.file}",
      reason: "a sound loads once its file is there",
    );
    expect(
      await sounds.of(placed(talk.tick)),
      "/talk/${talk.tick.file}",
      reason: "a sound that failed to load is loaded again",
    );
    await sounds.of(placed(talk.tick));
    expect(
      loads.where((path) => path.contains(talk.tick.hash)),
      hasLength(2),
      reason: "a sound that loaded is loaded only once",
    );

    final shifted = "/talk/${AudioFolders.pitched}/${talk.tick.hash}_24.wav";
    expect(
      await sounds.of(placed(talk.tick, cents: 24)),
      shifted,
      reason:
          "a shifted pick should load its rendered shift, played at its own "
          "speed",
    );
    await sounds.of(placed(talk.tick, cents: 24));
    expect(
      (prepared.where((path) => path == shifted).length, loads.last),
      (1, shifted),
      reason:
          "a shift should be rendered and loaded once, apart from its source",
    );
  });
}
