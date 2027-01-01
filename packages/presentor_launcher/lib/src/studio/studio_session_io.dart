import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/studio_audio_soloud.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_launcher/src/studio/talk_code_io.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:record/record.dart";

/// How to open the studio session of the talk whose file [writer] writes:
/// one plays the audio of its folders ([StudioFile.folders]) through SoLoud and records with the system's
/// microphone. Only a launcher on a desktop, run from a talks folder, opens
/// one; on any other platform, or without a writer, this gives null, so
/// nothing writes.
StudioSession Function()? studioSessionOf(
  StudioFile Function()? writer, {
  String? talkId,
  String? workspacePath,
}) {
  if (!_desktop || writer == null) return null;
  return () {
    final file = writer();
    unawaited(_meter(file.folders));
    final audio = SoloudStudioAudio(file.folders);
    return StudioSession(
      talkId: talkId,
      workspacePath: workspacePath,
      readAudio: _readAudio,
      file: file,
      audio: audio,
      previewFile: audio.previewFile,
      previewStream: audio.previewStream,
      filePeaks: audio.filePeaks,
      recorder: MicrophoneRecorder(),
      code: TalkCodeFiles(file.folder),
      takes: takeStoreOf(
        workspacePath: workspacePath,
        talkId: talkId,
        audioFolders: file.folders,
      ),
    );
  };
}

/// How to open what plays the audio in [folders] while a talk is presented:
/// on a desktop, where a launcher reads the talks folder, and null anywhere
/// else.
LiveSoundOutput Function()? liveSoundOf(AudioFolders folders) =>
    _desktop ? () => SoloudStudioAudio(folders) : null;

bool get _desktop => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.linux ||
  TargetPlatform.windows => true,
  _ => false,
};

/// Measures what the talk and the library hold unmeasured, away from the UI
/// thread. Its writes come back as any other process's do.
Future<void> _meter(AudioFolders folders) async {
  try {
    await Isolate.run(
      () => folders.meterSounds(p.join(folders.talk, StudioStore.file)),
    );
  } on Object catch (error) {
    debugPrint("studio: cannot measure the talk's sounds: $error");
  }
}

Future<StudioSound> _readAudio(String path) => Isolate.run(
  () => File(path).measured(name: p.basenameWithoutExtension(path)),
);

/// Records voice takes as 16 bit mono WAV at 48 kHz with the system's
/// microphone.
///
/// It takes hold of the microphone only once it starts recording, and
/// never again once it is disposed: a start that is still going when it
/// is disposed stops and lets go of what it started.
class MicrophoneRecorder implements StudioRecorder {
  AudioRecorder? _made;
  bool _disposed = false;
  final _level = StreamController<double>.broadcast();
  StreamSubscription<Amplitude>? _amplitude;

  @override
  Stream<double> get level => _level.stream;

  Future<bool>? _starting;

  @override
  Future<bool> start(String path) => _starting = _start(path);

  Future<bool> _start(String path) async {
    if (_disposed) return false;
    final recorder = _made ??= AudioRecorder();
    if (!await recorder.hasPermission() || _disposed) return false;
    await recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 48000,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      ),
      path: path,
    );
    if (_disposed) {
      await recorder.stop();
      return false;
    }
    _amplitude = recorder
        .onAmplitudeChanged(50.ms)
        .listen(
          (amplitude) => _level.add(
            ((amplitude.current + 60) / 60).clamp(0, 1).toDouble(),
          ),
        );
    return true;
  }

  @override
  Future<String?> stop() async {
    await _amplitude?.cancel();
    _amplitude = null;
    final recorder = _made;
    if (recorder == null) return null;
    final path = await recorder.stop();
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() <= 44) return null;
    return path;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _starting?.catchError((Object _) => false);
    await _amplitude?.cancel();
    await _level.close();
    await _made?.dispose();
    _made = null;
  }
}
