import "dart:async";
import "dart:io";
import "dart:isolate";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:record/record.dart";

/// How to open the studio session of the talk whose file [writer] writes:
/// one plays the audio of its folders ([StudioFile.folders]) through SoLoud and records with the system's
/// microphone. Only a launcher on a desktop, run from a talks folder, opens
/// one; on any other platform, or without a writer, this gives null, so
/// nothing writes.
StudioSession Function()? studioSessionOf(StudioFile Function()? writer) {
  final desktop = switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.linux ||
    TargetPlatform.windows => true,
    _ => false,
  };
  if (!desktop || writer == null) return null;
  return () {
    final file = writer();
    return StudioSession(
      file: file,
      audio: SoloudStudioAudio(file.folders),
      recorder: MicrophoneRecorder(),
    );
  };
}

/// Plays the studio's clips with SoLoud: every clip of one play is
/// started paused, delayed by its own number of samples and unpaused with
/// the others as one group, so each starts on its exact sample.
class SoloudStudioAudio implements StudioAudio {
  /// Plays the audio files in [folders], the talk's and the library's.
  SoloudStudioAudio(this.folders);

  /// The folders of the talk and of the sound library.
  final AudioFolders folders;

  late final _sources = SoundLoads<AudioSource>(
    folders,
    prepare: (placed) {
      final folders = this.folders;
      return Isolate.run(() => folders.readyPathOf(placed));
    },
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

  Future<void> _init() => _ready ??= _start();

  /// Starts the engine with a limiter on its whole output at
  /// [StudioSound.peakCeiling], as the film's mix has: it lowers only the
  /// moments sounds that play together would go over it, with no drive of
  /// its own.
  Future<void> _start() async {
    if (!_soloud.isInitialized) {
      await _soloud.init(sampleRate: 48000, bufferSize: 1024);
    }
    final limiter = _soloud.filters.limiterFilter;
    if (!limiter.isActive) limiter.activate();
    limiter.threshold.value = 0;
    limiter.outputCeiling.value = StudioSound.peakCeiling;
  }

  /// Plays [plays] together. Each voice plays at unity on both sides
  /// (`setPanAbsolute` 1, 1), as the film mixes a mono sound whole on both
  /// sides and a stereo one with its own sides: SoLoud's own pan would
  /// play a voice at the centre 3 dB quieter on each side.
  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    final generation = ++_generation;
    await _init();
    final sources = await Future.wait([
      for (final play in plays) _sources.of(play.placed),
    ]);
    final missing = {
      for (final (index, play) in plays.indexed)
        if (sources[index] == null) play.placed.sound,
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
        ..setPanAbsolute(handle, 1, 1)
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
  Future<List<double>?> peaks(PlacedClip placed, int count) async {
    final sound = placed.sound;
    final path = folders.sourceOf(placed);
    if (!File(path).existsSync()) return null;
    try {
      await _init();
      final samples = await _soloud.readSamplesFromFile(
        path,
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
