import "dart:async";
import "dart:io";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:record/record.dart";

/// How to open the studio session of the talk in [folder]: one writes the
/// talk's `studio.db`, plays through SoLoud and records with the system's
/// microphone. Only a launcher on a desktop, run from a talks folder, opens
/// one; on any other platform this gives null, so nothing writes.
StudioSession Function()? studioSessionOf(String folder) {
  final desktop = switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.linux ||
    TargetPlatform.windows => true,
    _ => false,
  };
  if (!desktop) return null;
  return () => StudioSession(
    file: StoreStudioFile(folder),
    audio: SoloudStudioAudio(folder),
    recorder: MicrophoneRecorder(),
  );
}

/// The `studio.db` of the talk in [folder], written through a
/// [StudioStore], made on the first write when the talk has none.
class StoreStudioFile implements StudioFile {
  /// The studio file of the talk in [folder].
  StoreStudioFile(this.folder);

  @override
  final String folder;

  StudioStore? _store;

  StudioStore get _open =>
      _store ??= StudioStore.create("$folder/${StudioStore.file}");

  @override
  AppliedChange apply(StudioChange change) =>
      _open.apply(change, folder: folder);

  String get _takes => "$folder/build/studio_takes";

  @override
  void discardTake(String path) {
    final file = File(path);
    if (!file.path.startsWith(_takes) || !file.existsSync()) return;
    file.deleteSync();
  }

  @override
  StudioSound measure(String path, {required String name}) =>
      File(path).measuredWav(name: name);

  @override
  String takePath() {
    Directory(_takes).createSync(recursive: true);
    return "$_takes/take_${DateTime.now().millisecondsSinceEpoch}.wav";
  }
}

/// Plays the studio's clips with SoLoud: every clip of one play is
/// started paused, delayed by its own number of samples and unpaused with
/// the others as one group, so each starts on its exact sample.
class SoloudStudioAudio implements StudioAudio {
  /// Plays the audio files of the talk in [folder].
  SoloudStudioAudio(this.folder);

  /// The talk's folder, which holds its `audio` folder.
  final String folder;

  late final _sources = SoundLoads<AudioSource>(
    folder,
    load: (path) async {
      await _init();
      return _soloud.loadFile(path);
    },
    exists: (path) => File(path).existsSync(),
  );
  final _playing = <SoundHandle>[];
  final _fades = <Timer>[];
  Future<void>? _ready;
  int _generation = 0;

  SoLoud get _soloud => SoLoud.instance;

  Future<void> _init() => _ready ??= _soloud.isInitialized
      ? Future.value()
      : _soloud.init(sampleRate: 48000, bufferSize: 1024);

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    final generation = ++_generation;
    await _init();
    final sources = await Future.wait([
      for (final play in plays) _sources.of(play.placed.clip.sound),
    ]);
    final missing = {
      for (final (index, play) in plays.indexed)
        if (sources[index] == null) play.placed.clip.sound,
    }.toList();
    if (generation != _generation) return missing;
    _stopNow();
    final rate = _soloud.sampleRate;
    for (final (index, play) in plays.indexed) {
      final source = sources[index];
      if (source == null) continue;
      final fade = play.fade;
      final handle = _soloud.play(
        source,
        paused: true,
        volume: play.volume * (fade?.from ?? 1),
      );
      _soloud
        ..seek(handle, play.seek)
        ..setDelaySamples(handle, play.delayIn(rate))
        ..scheduleStop(handle, play.delay + play.plays);
      _playing.add(handle);
      if (fade != null) {
        _fades.add(
          Timer(play.delay + fade.after, () {
            if (_soloud.getIsValidVoiceHandle(handle)) {
              _soloud.fadeVolume(handle, 0, fade.length);
            }
          }),
        );
      }
    }
    if (_playing.isEmpty) return missing;
    final group = _soloud.createVoiceGroup();
    _soloud
      ..addVoicesToGroup(group, _playing)
      ..setPause(group, false)
      ..destroyVoiceGroup(group);
    return missing;
  }

  void _stopNow() {
    for (final timer in _fades) {
      timer.cancel();
    }
    _fades.clear();
    for (final handle in _playing) {
      if (!_soloud.getIsValidVoiceHandle(handle)) continue;
      unawaited(_soloud.stop(handle));
    }
    _playing.clear();
  }

  @override
  Future<void> stop() async {
    _generation++;
    if (!_soloud.isInitialized) return;
    _stopNow();
  }

  @override
  Future<List<double>?> peaks(StudioSound sound, int count) async {
    if (!File("$folder/${sound.file}").existsSync()) return null;
    try {
      await _init();
      final samples = await _soloud.readSamplesFromFile(
        "$folder/${sound.file}",
        count,
        average: true,
      );
      final top = samples.fold<double>(
        0,
        (top, value) => max(top, value.abs()),
      );
      if (top == 0) return List.filled(samples.length, 0);
      return [for (final value in samples) value.abs() / top];
    } on Object catch (error) {
      debugPrint("studio: cannot read the waveform of ${sound.name}: $error");
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    for (final source in _sources.loaded) {
      unawaited(_soloud.disposeSource(source));
    }
    _sources.clear();
  }
}

/// Records voice takes as 16 bit mono WAV at 48 kHz with the system's
/// microphone.
///
/// It takes hold of the microphone only once it starts recording.
class MicrophoneRecorder implements StudioRecorder {
  AudioRecorder? _made;

  AudioRecorder get _recorder => _made ??= AudioRecorder();
  final _level = StreamController<double>.broadcast();
  StreamSubscription<Amplitude>? _amplitude;

  @override
  Stream<double> get level => _level.stream;

  @override
  Future<bool> start(String path) async {
    if (!await _recorder.hasPermission()) return false;
    await _recorder.start(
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
    _amplitude = _recorder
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
    await _amplitude?.cancel();
    await _level.close();
    await _made?.dispose();
    _made = null;
  }
}
