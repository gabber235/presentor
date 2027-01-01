import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";

/// Plays nothing, for a presenter view beside the page that does.
class SilentSound implements LiveSoundOutput {
  final _clock = Stopwatch()..start();

  @override
  Duration get now => _clock.elapsed;

  @override
  bool has(PlacedClip clip) => true;

  @override
  Future<bool> load(PlacedClip clip) async => true;

  @override
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  }) => const _SilentVoice();

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {}

  @override
  LiveVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop = false,
  }) => const _SilentVoice();

  @override
  void setVolume(LiveSoundPart part, double gain) {}

  @override
  Future<void> dispose() async {}
}

class _SilentVoice implements LiveVoice, LiveBedVoice {
  const _SilentVoice();

  @override
  bool get started => true;

  @override
  bool get ended => true;

  @override
  void pause({Duration fade = Duration.zero}) {}

  @override
  void resume() {}

  @override
  void fadeTo(double level, {required Duration over}) {}

  @override
  void stop({Duration fade = Duration.zero}) {}
}
