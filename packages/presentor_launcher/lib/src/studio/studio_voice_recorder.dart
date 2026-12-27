import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// The one owner of the microphone while a studio is open: it starts and
/// stops a recording, and keeps what was said as the voice of a stage.
///
/// A recording is not over when it stops: the microphone still finishes its
/// file, which is then measured and written. [close] waits for all of that,
/// so nothing said is lost when the studio closes.
class StudioVoiceRecorder {
  /// Records with the microphone and the file of [session]. [place] writes a
  /// recording as a clip and gives why it could not, or null. [say] shows
  /// what went wrong, or null once nothing does, and [onChanged] hears every
  /// other change.
  StudioVoiceRecorder(
    this.session, {
    required this.place,
    required this.say,
    required this.onChanged,
  });

  /// The microphone and the studio file.
  final StudioSession session;

  /// Writes the clip and its sound, with the audio at the path, as one edit.
  final Future<String?> Function(
    StudioClip clip,
    StudioSound sound,
    String path,
  )
  place;

  /// Shows a problem, or takes the last one away.
  final void Function(String? problem) say;

  /// Hears that [recording] or [saving] changed.
  final void Function() onChanged;

  Future<bool>? _starting;
  ({String stage, String path})? _running;
  Future<StudioClip?>? _saving;
  bool _closed = false;

  /// Whether the microphone records.
  bool get recording => _running != null;

  /// Whether a recording that was stopped is still being written.
  bool get saving => _saving != null;

  /// Starts recording for the stage of [key]; false when that did not work,
  /// which is said, and while another recording starts, runs or is saved.
  Future<bool> start(String key) {
    if (recording || saving || _starting != null || _closed) {
      return Future.value(false);
    }
    return _starting = _start(key).whenComplete(() => _starting = null);
  }

  Future<bool> _start(String key) async {
    final String path;
    try {
      path = session.file.takePath();
    } on StateError catch (error) {
      say(error.message);
      return false;
    }
    final bool started;
    try {
      started = await session.recorder.start(path);
    } on Object catch (error) {
      session.file.discardTake(path);
      say("The microphone did not start: $error");
      return false;
    }
    if (_closed) {
      if (started) await session.recorder.stop();
      session.file.discardTake(path);
      return false;
    }
    if (!started) {
      session.file.discardTake(path);
      say(
        "The microphone may not be used; allow it in the system's privacy "
        "settings",
      );
      return false;
    }
    _running = (stage: key, path: path);
    say(null);
    return true;
  }

  /// Stops recording and places what was said as the voice of its stage;
  /// gives that clip, or null when nothing was recorded or it could not be
  /// written, which is said. What could not be written stays where it was
  /// recorded, in the talk's `build/studio_takes`.
  Future<StudioClip?> stop() {
    final running = _running;
    if (running == null) return _saving ?? Future.value();
    _running = null;
    final saving = _saving = _save(running.stage, running.path).whenComplete(
      () {
        _saving = null;
        onChanged();
      },
    );
    onChanged();
    return saving;
  }

  Future<StudioClip?> _save(String stage, String take) async {
    final String? path;
    try {
      path = await session.recorder.stop();
    } on Object catch (error) {
      session.file.discardTake(take);
      say("The recording could not be stopped: $error");
      return null;
    }
    if (path == null) {
      session.file.discardTake(take);
      return null;
    }
    final StudioSound sound;
    try {
      sound = await session.file.measure(
        path,
        name: "${stage.split("/").last} voice",
      );
    } on FormatException catch (error) {
      session.file.discardTake(path);
      say("The recording could not be read: ${error.message}");
      return null;
    } on Object catch (error) {
      _keepAside(stage, path, "$error");
      return null;
    }
    final clip = StudioClip(
      track: ClipTrack.voice,
      key: stage,
      sound: TalkSound(sound),
    );
    if (await place(clip, sound, path) case final why?) {
      _keepAside(stage, path, why);
      return null;
    }
    session.file.discardTake(path);
    return clip;
  }

  void _keepAside(String stage, String path, String why) => say(
    "The recording could not be saved ($why). It is kept at $path; add it "
    "with presentor studio clip add <talk> $stage $path",
  );

  /// Waits until a recording that was stopped is saved.
  Future<void> get idle async => _saving;

  /// Waits for a recording that is still starting, and keeps one that runs or
  /// is being saved, so the microphone is off once it completes. Nothing is
  /// recorded any more after that.
  Future<void> close() async {
    _closed = true;
    await _starting;
    await stop();
  }
}
