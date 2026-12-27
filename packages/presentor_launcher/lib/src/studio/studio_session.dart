import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";

/// One talk's studio file as the launcher follows it: its layer, [live],
/// and how to open the session that writes it ([openSession]), when the
/// launcher may.
@immutable
class TalkStudio {
  /// The studio of a talk whose file gives [live], written through a
  /// session [openSession] opens when there is one.
  const TalkStudio(this.live, {this.openSession, this.openSound, this.library});

  /// The studio layer the talk's file holds, changed live when the file
  /// changes, by the studio or by another process such as an agent's CLI
  /// command.
  final ValueListenable<StudioLayer> live;

  /// Opens a session that writes the file, plays and records, for as long
  /// as the studio is open: the studio opens one with S and disposes it
  /// once it closed, after a take being recorded is kept. Null where the
  /// launcher may not write, such as in a built app or on the web.
  final StudioSession Function()? openSession;

  /// The sound library of the talks folder, followed live, which picks the
  /// automatic sounds of a talk that is presented; null without one.
  final ValueListenable<SoundLibrary>? library;

  /// Opens what plays the talk's sound while it is presented, or null where
  /// there is no audio to play, such as in an exported app or on the web.
  final LiveSoundOutput Function()? openSound;
}

/// What of the talk plays with a sound that is tried: its clips, and how long
/// after them the sound starts.
typedef StudioBackdrop = ({List<ClipMix> clips, Duration lead});

/// How long the talk plays before a sound that is tried with it ([lead]) and
/// after it ([tail]), both zero for a sound heard alone.
typedef TalkAround = ({Duration lead, Duration tail});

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
    this.talkId,
    this.workspacePath,
    this.readAudio,
    this.previewFile,
    this.previewStream,
    this.filePeaks,
    this.takes,
    this.code,
  });

  /// Identifier used by the local film command.
  final String? talkId;

  /// Root of the talks folder when opened from source.
  final String? workspacePath;

  /// Measures a local file off the UI thread.
  final Future<StudioSound> Function(String path)? readAudio;

  /// Plays a temporary file from a time in it, a gain in decibels over how
  /// it was recorded, until [StudioAudio.stop] or its preview limit, alone or
  /// with the talk.
  final Future<void> Function(
    String path,
    Duration from,
    Duration length,
    double gain,
    StudioBackdrop? talk,
  )?
  previewFile;

  /// Plays an audio file that is still coming in, as [previewFile] plays one
  /// that is there, and returns once it sounds.
  final Future<void> Function(
    Stream<Uint8List> bytes,
    Duration length,
    double gain,
    StudioBackdrop? talk,
  )?
  previewStream;

  /// How loud a number of equal parts of a local file are, from 0 to 1, or
  /// null when it cannot be read.
  final Future<List<double>?> Function(String path, int count)? filePeaks;

  /// Where the performances of the talk that the presenter records are kept,
  /// or null where they are not.
  final TakeStore? takes;

  /// The talk's code, or null where it does not run from source.
  final TalkCode? code;

  /// The talk's studio file.
  final StudioFile file;

  /// Plays the talk's clips.
  final StudioAudio audio;

  /// Records a voice take.
  final StudioRecorder recorder;

  /// Lets go of the audio device, the microphone, every loaded sound and
  /// the file; the studio does so only once a take being recorded was
  /// kept and its edits were written. Each is let go even when letting go
  /// of one before it failed, and a failure is thrown once all were.
  Future<void> dispose() async {
    try {
      await audio.dispose();
    } finally {
      try {
        await recorder.dispose();
      } finally {
        await file.close();
      }
    }
  }
}

/// The studio file of one talk, as the launcher's studio writes it.
///
/// The launcher has one owner of each talk's file, which follows it and
/// writes it, away from the UI thread: an edit is sent ([apply]) and what
/// it did comes back on [events], in the one order of everything that
/// happened to the file, so the studio tells its own edits from another
/// process's changes without guessing.
abstract interface class StudioFile {
  /// The folder of the talk, where its `studio.db` and `audio` folder are.
  String get folder;

  /// Where the audio of the talk and of the folder's sound library is.
  AudioFolders get folders;

  /// The folder's sound library as it was last read: the groups the kinds
  /// a play hits pick from.
  SoundLibrary get library;

  /// Why nothing of the file reads, or null when it does or there is none:
  /// what [events] told last ([StudioFileBroken]).
  StudioFileBroken? get broken;

  /// Puts the copy Studio keeps of the file in its place, or clears the way
  /// for a new one without a copy, and keeps the file that did not read
  /// ([StudioBackup.restore]). What the talk then holds comes on [events].
  ///
  /// Throws a [StateError] saying why when it could not.
  Future<void> repair();

  /// The rows the file held when it was last told of, those that do not
  /// read too: what the studio shows an edit on until the file gives its
  /// rows back.
  StudioRows get rows;

  /// What happens to the file, in the order it happens: what another
  /// process wrote ([StudioFileRead]), and for every [apply], in the order
  /// they were sent, what it did ([StudioFileWrote]) or why it could not
  /// be written ([StudioFileFailed]). A file that stops reading is told of
  /// too ([StudioFileBroken]).
  Stream<StudioFileEvent> get events;

  /// Sends [change] to be written in one transaction (`StudioStore.apply`);
  /// what it did comes on [events].
  void apply(StudioChange change);

  /// The sound of the WAV file at [path], measured away from the UI
  /// thread, called [name].
  ///
  /// Throws a [FormatException] when the file is no WAV it can read.
  Future<StudioSound> measure(String path, {required String name});

  /// A fresh path in the talk's folder to record a take into.
  String takePath();

  /// Adds [sound], whose audio is at [path], to the sound library every talk
  /// of the folder shares, with its credits, and to the group [group] when
  /// that is given.
  /// [library] holds it once this completes.
  ///
  /// Throws a [StateError] saying why when it could not be written, such as
  /// for a talk opened without a library.
  Future<void> addToLibrary(StudioSound sound, String path, {String? group});

  /// Removes the take at [path], once it was added, or once it turned out
  /// to be no take, such as no WAV.
  void discardTake(String path);

  /// Lets go of the file once a copy of it is kept: [events] ends.
  Future<void> close();
}

/// Something that happened to a talk's studio file ([StudioFile.events]).
@immutable
sealed class StudioFileEvent {
  const StudioFileEvent();
}

/// Another process changed the file, which now holds [rows].
final class StudioFileRead extends StudioFileEvent {
  /// The file now holds [rows].
  const StudioFileRead(this.rows);

  /// The rows the file holds, those that do not read too.
  final StudioRows rows;

  /// What the file holds as a deck plays it.
  StudioLayer get layer => rows.layer;
}

/// The next change sent was written, and did [applied].
final class StudioFileWrote extends StudioFileEvent {
  /// The change did [applied].
  const StudioFileWrote(this.applied);

  /// What the change did.
  final AppliedChange applied;
}

/// The next change sent could not be written, for [reason].
final class StudioFileFailed extends StudioFileEvent {
  /// The change was not written, for [reason].
  const StudioFileFailed(this.reason);

  /// Why, such as a value a setting cannot hold or a file that is gone.
  final String reason;
}

/// Nothing of the file reads any more, for [reason], such as after a crash
/// halfway a save.
final class StudioFileBroken extends StudioFileEvent {
  /// The file does not read for [reason], and Studio kept a copy of it at
  /// [backup], when it has one.
  const StudioFileBroken(this.reason, {this.backup});

  /// What is wrong, in one sentence.
  final String reason;

  /// When the copy [StudioFile.repair] puts back was made, or null when
  /// there is none.
  final DateTime? backup;
}

/// The sounds of a talk, loaded once each by the file a placed clip plays
/// ([AudioFolders.pathOf]): the talk's audio, or for a pick the library's
/// ([AudioFolders.sourceOf]), or a pick's pitch shift, which [prepare]
/// renders first. A sound whose file is not
/// there ([exists]) or does not load is left out and loaded again the next
/// time it is asked for, so a missing or unpulled file mutes only its own
/// clips until it is there.
class SoundLoads<T extends Object> {
  /// Loads the sounds in [folders] with [load], once each, from the path
  /// [prepare] makes ready.
  SoundLoads(
    this.folders, {
    required this.prepare,
    required this.load,
    required this.exists,
  });

  /// The folders of the talk and of the sound library.
  final AudioFolders folders;

  /// Makes the file a placed clip plays ready and gives its path, such as
  /// by rendering a pick's pitch shift.
  final Future<String> Function(PlacedClip placed) prepare;

  /// Loads the audio file at a path.
  final Future<T> Function(String path) load;

  /// Whether a file is at a path.
  final bool Function(String path) exists;

  final _loaded = <String, T>{};
  final _loading = <String, Future<T?>>{};

  /// Every sound loaded so far.
  Iterable<T> get loaded => _loaded.values;

  /// The audio [placed] plays when it is loaded already, or null.
  T? loadedOf(PlacedClip placed) => _loaded[folders.pathOf(placed)];

  /// The audio [placed] plays, loaded, or null when its sound's file is
  /// not there or does not load.
  Future<T?> of(PlacedClip placed) async {
    final path = folders.pathOf(placed);
    if (_loaded[path] case final source?) return source;
    if (!exists(folders.sourceOf(placed))) return null;
    return _loading[path] ??= _loadOnce(path, placed);
  }

  Future<T?> _loadOnce(String path, PlacedClip placed) async {
    try {
      return _loaded[path] = await load(await prepare(placed));
    } on Object catch (error) {
      debugPrint("studio: cannot load $path: $error");
      return null;
    } finally {
      unawaited(_loading.remove(path));
    }
  }

  /// Waits for outstanding loads so a closing session can release them.
  Future<void> drain() async {
    await Future.wait(_loading.values.toList());
  }

  /// Forgets every loaded sound.
  void clear() {
    _loaded.clear();
    _loading.clear();
  }
}

/// A short queue of upcoming starts. A delayed voice counts against the
/// native voice limit even while it is silent. Schedule the next start
/// across a gap so that the engine clock continues to run.
class StudioPlaybackQueue {
  /// Orders the mix once without changing the caller's timeline.
  StudioPlaybackQueue(Iterable<ClipMix> mix)
    : _mix = mix.toList()..sort((a, b) => a.delay.compareTo(b.delay));

  static final _ahead = 1500.ms;
  final List<ClipMix> _mix;
  int _next = 0;

  /// Number of voices needed for overlapping clips and pending starts.
  int get capacity {
    final ends = [for (final play in _mix) play.delay + play.plays]..sort();
    var finished = 0;
    var peak = 0;
    for (final (index, play) in _mix.indexed) {
      final time = play.delay - _ahead;
      while (finished < index && ends[finished] < time) {
        finished++;
      }
      final active = index + 1 - finished;
      if (active > peak) peak = active;
    }
    return peak + 2;
  }

  /// Takes the starts due in the current scheduling window, once each.
  Iterable<ClipMix> take(Duration elapsed) sync* {
    if (_next > 0 && _mix[_next - 1].delay > elapsed + _ahead) return;
    while (_next < _mix.length) {
      final play = _mix[_next++];
      if (play.delay + play.plays <= elapsed) continue;
      yield play;
      if (play.delay > elapsed + _ahead) break;
    }
  }

  /// When to fill the queue again, or null once the last clip was queued.
  Duration? refillAfter(Duration elapsed) {
    if (_next == _mix.length) return null;
    final last = _mix[_next == 0 ? 0 : _next - 1];
    final wait = last.delay - elapsed - _ahead;
    return wait < 250.ms ? 250.ms : wait;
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

  /// The peaks of the sound [placed] plays, from the talk's audio or for a
  /// pick the library's ([AudioFolders.sourceOf]), in [count] parts, each
  /// from 0 to 1, to draw its waveform, or null when it cannot be read.
  Future<List<double>?> peaks(PlacedClip placed, int count);

  /// Lets go of the audio device and every loaded sound.
  Future<void> dispose();
}

/// An audio device that can open the pinned files of a recorded performance.
abstract interface class TakeAudioOutput implements StudioAudio {
  /// A separately owned player using the same engine and [folders].
  StudioAudio forFolders(AudioFolders folders);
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
  Future<List<double>?> peaks(PlacedClip placed, int count) async => null;

  @override
  Future<void> dispose() async {}
}
