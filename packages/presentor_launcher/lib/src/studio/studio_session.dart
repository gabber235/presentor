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
  /// there is no audio to play, such as on a phone.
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
