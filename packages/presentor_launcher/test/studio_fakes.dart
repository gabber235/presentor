import "dart:async";

import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// Audio that sounds nothing and keeps what it was asked to play.
class RecordingStudioAudio extends SilentStudioAudio {
  /// Every mix it was asked to play, in order.
  final played = <List<ClipMix>>[];

  /// The hashes of sounds it cannot load.
  final missing = <String>{};

  /// How often the peaks of a sound were read, by its hash.
  final peaksAsked = <String, int>{};

  /// How often it was told to stop.
  int stops = 0;

  /// What holds up the start of a mix, when set.
  Completer<void>? loading;

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    played.add(plays);
    if (loading case final gate?) await gate.future;
    return [
      for (final play in plays)
        if (missing.contains(play.placed.sound.hash)) play.placed.sound,
    ];
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<List<double>?> peaks(PlacedClip placed, int count) async {
    final hash = placed.sound.hash;
    peaksAsked.update(hash, (asked) => asked + 1, ifAbsent: () => 1);
    return missing.contains(hash) ? null : List.filled(count, 0.5);
  }
}

/// A microphone that hears nothing.
class SilentRecorder implements StudioRecorder {
  /// Creates a microphone that hears nothing.
  const SilentRecorder();

  @override
  Future<bool> start(String path) async => true;

  @override
  Future<String?> stop() async => null;

  @override
  Stream<double> get level => const Stream.empty();

  @override
  Future<void> dispose() async {}
}
