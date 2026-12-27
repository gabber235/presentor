import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/recording_output.dart";
import "package:presentor_launcher/src/studio/live_beds.dart";
import "package:presentor_launcher/src/studio/recorded_sound_output.dart";

class _Page extends Slide {
  const _Page();
  @override
  String get id => "demo";
  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("go", (ref) => const []);
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class _Sink implements TakeMediaSink {
  _Sink(this.manifest);
  final TakeManifest manifest;
  final records = <TakeRecord>[];
  final pinned = <PlacedClip>[];
  @override
  void add(TakeRecord record) => records.add(record);
  @override
  void pinSound(PlacedClip clip) => pinned.add(clip);
  @override
  Future<void> close() async {}
  PerformanceTake get take =>
      readTakeLog(encodeTakeHeader(manifest) + encodeTakeBatch(records)).take!;
}

class _Output extends RecordingOutput implements LiveBedOutput {
  _Output(super.clock);
  @override
  bool has(PlacedClip clip) => true;
  @override
  Future<bool> load(PlacedClip clip) async => true;
  @override
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  }) => _Bed();
}

class _Bed implements LiveBedVoice {
  @override
  void fadeTo(double level, {required Duration over}) {}
  @override
  void stop({Duration fade = Duration.zero}) {}
}

PlacedClip _clip(int cents) {
  final sound = StudioSound(
    hash: "a" * 64,
    name: "tone",
    format: "wav",
    length: 5.seconds,
  );
  return PlacedClip(
    StudioClip(
      id: "tone",
      track: ClipTrack.sound,
      key: "demo/go",
      sound: TalkSound(sound),
    ),
    sound,
    "demo/go",
    Duration.zero,
    cents: cents,
  );
}

void main() {
  testWidgets(
    "the actual output records effect cancellation, parked voices and bed automation",
    (tester) async {
      final show = Presentor(signals: Signals(), slides: const [_Page()]);
      addTearDown(show.dispose);
      late _Sink sink;
      final recorder = TakeRecorder(
        id: "audio",
        talk: "demo",
        title: "Demo",
        capturesAudio: true,
        open: (manifest) => sink = _Sink(manifest),
      )..follow(show);
      final output = recordSoundOutput(
        _Output(tester.binding.clock.now),
        () => recorder,
      )..setVolume(LiveSoundPart.music, .5);
      final first = output.start(
        _clip(31),
        part: LiveSoundPart.effects,
        delay: Duration.zero,
      );
      await tester.pump(100.ms);
      final cancelled = output.start(
        _clip(-31),
        part: LiveSoundPart.effects,
        delay: 500.ms,
      );
      await tester.pump(100.ms);
      cancelled.stop(fade: 250.ms);
      final mix = ClipMix.levelled(
        _clip(0),
        delay: Duration.zero,
        seek: 1.seconds,
        plays: 3.seconds,
        startsAt: 0,
        fades: const [],
      );
      final beds = output as LiveBedOutput;
      final bed = beds.playBed(
        mix,
        part: LiveSoundPart.music,
        at: beds.now + 60.ms,
      )..fadeTo(1, over: 500.ms);
      await tester.pump(1.seconds);
      first.pause();
      await tester.pump(2.seconds);
      first.resume();
      bed.stop(fade: 200.ms);
      await tester.pump(1.seconds);
      await recorder.close();
      final resolved = ResolvedTake(sink.take);
      final played = resolved.recordedSound;
      expect(
        sink.pinned,
        hasLength(3),
        reason: "each chosen source should be pinned before playback",
      );
      expect(
        played.any((mix) => mix.placed.cents == -31),
        isFalse,
        reason: "the cancelled pending effect should stay absent in a take",
      );
      expect(
        played.where((mix) => mix.placed.cents == 31),
        hasLength(2),
        reason:
            "review should split the voice while retaining its source phase",
      );
      final music = played
          .where((mix) => mix.placed.clip.track == ClipTrack.music)
          .single;
      expect(
        music.startsAt,
        0,
        reason: "the bed should retain its recorded fade in",
      );
      expect(
        music.levelAt(600.ms),
        .5,
        reason: "the channel gain and fade envelope should both survive",
      );
      expect(
        music.seek,
        1.seconds,
        reason: "the exact bed source offset should survive",
      );
      await output.dispose();
      recorder.dispose();
    },
  );
}
