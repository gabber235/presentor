import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// What the launcher knows of one talk's studio file: its layer, [live],
/// and how to open the session that writes it ([openSession]), when the
/// launcher may.
@immutable
class TalkStudio {
  /// The studio of a talk whose file gives [live], written through a
  /// session [openSession] opens when there is one.
  const TalkStudio(this.live, {this.openSession});

  /// The studio layer of the talk with the version of the file it was read
  /// at, changed live when the file changes, by the studio or by another
  /// process such as an agent's CLI command.
  final ValueListenable<StudioSnapshot> live;

  /// Opens a session that writes the file, plays and records, for as long
  /// as the studio is open: the studio opens one with S and disposes it
  /// once it closed, after a take being recorded is kept. Null where the
  /// launcher may not write, such as in a built app or on the web.
  final StudioSession Function()? openSession;
}

/// What the launcher's studio needs to write one talk: the file it writes,
/// the audio it plays and the recorder it records a voice take with.
///
/// Only a launcher run from a talks folder on a desktop opens one
/// ([studioSessionOf]); a built app and the web have none, so they never
/// write. The studio owns the one it opens, from S until it closed.
class StudioSession {
  /// The session of a talk written through [file], heard through [audio]
  /// and recorded with [recorder].
  const StudioSession({
    required this.file,
    required this.audio,
    required this.recorder,
  });

  /// The talk's studio file.
  final StudioFile file;

  /// Plays the talk's clips.
  final StudioAudio audio;

  /// Records a voice take.
  final StudioRecorder recorder;

  /// Lets go of the audio device, the microphone and every loaded sound;
  /// the studio does so only once a take being recorded was kept.
  Future<void> dispose() async {
    await audio.dispose();
    await recorder.dispose();
  }
}

/// The studio file of one talk, as the launcher's studio writes it.
abstract interface class StudioFile {
  /// The folder of the talk, where its `studio.db` and `audio` folder are.
  String get folder;

  /// Writes [change] in one transaction (`StudioStore.apply`) and returns
  /// what it did: the layer after it, its undo and what it skipped.
  ///
  /// Throws what the store throws, such as a [FormatException] for a value
  /// a setting cannot hold.
  AppliedChange apply(StudioChange change);

  /// The sound of the WAV file at [path], measured, called [name].
  StudioSound measure(String path, {required String name});

  /// A fresh path in the talk's folder to record a take into.
  String takePath();

  /// Removes the take at [path], once it was added, or once it turned out
  /// to be no take, such as no WAV.
  void discardTake(String path);
}

/// The sounds of a talk, loaded once each by their hash with [load] from
/// the file a sound names in the talk's folder. A sound whose file is not
/// there ([exists]) or does not load is left out and loaded again the next
/// time it is asked for, so a missing or unpulled file mutes only its own
/// clips until it is there.
class SoundLoads<T extends Object> {
  /// Loads the sounds of the talk in [folder] with [load], once each.
  SoundLoads(this.folder, {required this.load, required this.exists});

  /// The talk's folder, which holds its `audio` folder.
  final String folder;

  /// Loads the audio file at a path.
  final Future<T> Function(String path) load;

  /// Whether a file is at a path.
  final bool Function(String path) exists;

  final _loaded = <String, T>{};
  final _loading = <String, Future<T?>>{};

  /// Every sound loaded so far.
  Iterable<T> get loaded => _loaded.values;

  /// [sound] loaded, or null when its file is not there or does not load.
  Future<T?> of(StudioSound sound) async {
    if (_loaded[sound.hash] case final source?) return source;
    final path = "$folder/${sound.file}";
    if (!exists(path)) return null;
    return _loading[sound.hash] ??= _loadOnce(sound.hash, path);
  }

  Future<T?> _loadOnce(String hash, String path) async {
    try {
      return _loaded[hash] = await load(path);
    } on Object catch (error) {
      debugPrint("studio: cannot load $path: $error");
      return null;
    } finally {
      unawaited(_loading.remove(hash));
    }
  }

  /// Forgets every loaded sound.
  void clear() {
    _loaded.clear();
    _loading.clear();
  }
}

/// Plays a talk's clips for the studio.
abstract interface class StudioAudio {
  /// Starts [plays], each after its delay, together on one clock, and
  /// stops whatever played before; returns the sounds it could not load,
  /// such as audio that is missing or not pulled yet, whose clips stay
  /// silent while the others play. It loads such a sound again on a later
  /// play, so it plays once its file is there.
  Future<List<StudioSound>> play(List<ClipMix> plays);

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
  Future<List<StudioSound>> play(List<ClipMix> plays) async => const [];

  @override
  Future<void> stop() async {}

  @override
  Future<List<double>?> peaks(StudioSound sound, int count) async => null;

  @override
  Future<void> dispose() async {}
}
