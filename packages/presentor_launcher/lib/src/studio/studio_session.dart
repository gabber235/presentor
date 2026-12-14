import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What the launcher's studio needs of one talk: its studio layer as it is
/// now, the file it writes, the audio it plays and the recorder it records
/// a voice take with.
///
/// Only a launcher run from a talks folder on a desktop has one
/// ([openStudioSession]); a built app and the web have none, so they never
/// write.
class StudioSession {
  /// The session of a talk whose studio layer is [layer], written through
  /// [file], heard through [audio] and recorded with [recorder].
  const StudioSession({
    required this.layer,
    required this.file,
    required this.audio,
    required this.recorder,
  });

  /// The studio layer of the talk, changed live when the file changes, by
  /// the studio or by another process such as an agent's CLI command.
  final ValueListenable<StudioLayer> layer;

  /// The talk's studio file.
  final StudioFile file;

  /// Plays the talk's clips.
  final StudioAudio audio;

  /// Records a voice take.
  final StudioRecorder recorder;
}

/// A change to a talk's studio file: [cells] to their value, or back to the
/// code where the value is null, and [clips] by id to the clip, or removed
/// where it is null. [audio] gives, by sound hash, the audio file a new
/// sound of a clip is copied from.
@immutable
class StudioChange {
  /// Creates a change of [cells], [clips] and the [audio] they need.
  const StudioChange({
    this.cells = const {},
    this.clips = const {},
    this.audio = const {},
  });

  /// The settings to write, by cell; a null value unsets the cell.
  final Map<StudioCell, Object?> cells;

  /// The clips to write, by id; a null clip removes it.
  final Map<String, StudioClip?> clips;

  /// The audio file of each new sound, by its hash.
  final Map<String, String> audio;

  /// Whether the change changes nothing.
  bool get isEmpty => cells.isEmpty && clips.isEmpty;
}

/// The studio file of one talk, as the launcher's studio writes it.
abstract interface class StudioFile {
  /// The folder of the talk, where its `studio.db` and `audio` folder are.
  String get folder;

  /// Writes [change] and returns the layer the file holds after it.
  ///
  /// Throws what the store throws, such as a [FormatException] for a value
  /// a setting cannot hold.
  StudioLayer apply(StudioChange change);

  /// The sound of the WAV file at [path], measured, called [name].
  StudioSound measure(String path, {required String name});

  /// A fresh path in the talk's folder to record a take into.
  String takePath();
}

/// One clip to start when the studio plays: [placed], starting [delay]
/// after play starts, from [seek] into its sound, for [plays], at
/// [volume] (linear), fading out over [ClipTrack.handover] from
/// [fadeAfter] after play starts when a later piece of music took over.
typedef ClipPlay = ({
  PlacedClip placed,
  Duration delay,
  Duration seek,
  Duration plays,
  double volume,
  Duration? fadeAfter,
});

/// Plays the clips of a timeline from a moment, as the film mixes them.
extension StudioPlayback on Iterable<PlacedClip> {
  /// Every clip that sounds at or after [from], with when it starts after
  /// [from] and where in its sound: a clip already playing at [from]
  /// starts at once, from as far into its sound as it got.
  List<ClipPlay> playsFrom(Duration from) => [
    for (final placed in this)
      if (placed.end > from) _play(placed, from, placed.end),
  ];

  /// The clips that sound at [at], each for [length] from there, as a
  /// scrub plays them.
  List<ClipPlay> scrubAt(Duration at, {Duration length = scrubLength}) => [
    for (final placed in this)
      if (placed.start <= at && placed.end > at)
        _play(placed, at, at + length < placed.end ? at + length : placed.end),
  ];

  /// How long a scrub sounds.
  static const scrubLength = Duration(milliseconds: 120);

  static ClipPlay _play(PlacedClip placed, Duration from, Duration end) {
    final starts = placed.start > from ? placed.start : from;
    final fade = placed.fadeAt;
    return (
      placed: placed,
      delay: starts - from,
      seek: placed.clip.from + (starts - placed.start),
      plays: end - starts,
      volume: volumeOf(placed.clip.gain),
      fadeAfter: fade == null
          ? null
          : (fade > from ? fade - from : Duration.zero),
    );
  }
}

/// The linear volume of a gain of [decibels].
double volumeOf(double decibels) => pow(10, decibels / 20).toDouble();

/// Plays a talk's clips for the studio.
abstract interface class StudioAudio {
  /// Starts [plays], each after its delay, together on one clock, and
  /// stops whatever played before.
  Future<void> play(List<ClipPlay> plays);

  /// Stops every clip.
  Future<void> stop();

  /// The peaks of the sound [sound] in [count] parts, each from 0 to 1, to
  /// draw its waveform, or null when it cannot be read.
  Future<List<double>?> peaks(StudioSound sound, int count);

  /// Lets go of the audio device and every loaded sound.
  Future<void> dispose();
}

/// Records voice takes for the studio.
abstract interface class StudioRecorder {
  /// Starts recording into the WAV file at [path]; false when the
  /// microphone may not be used.
  Future<bool> start(String path);

  /// Stops recording and returns the path of the WAV it wrote, or null
  /// when nothing was recorded.
  Future<String?> stop();

  /// How loud the input is now, from 0 to 1, while recording.
  Stream<double> get level;

  /// Lets go of the microphone.
  Future<void> dispose();
}

/// Audio that plays nothing, for a studio without sound.
class SilentStudioAudio implements StudioAudio {
  /// Creates audio that plays nothing.
  const SilentStudioAudio();

  @override
  Future<void> play(List<ClipPlay> plays) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<List<double>?> peaks(StudioSound sound, int count) async => null;

  @override
  Future<void> dispose() async {}
}
