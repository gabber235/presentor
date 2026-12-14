import "dart:async";
import "dart:io";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:record/record.dart";

/// The studio session of the talk in [folder], whose layer the launcher
/// follows live in [layer]: it writes the talk's `studio.db`, plays
/// through SoLoud and records with the system's microphone. Only a
/// launcher on a desktop, run from a talks folder, opens one; on any other
/// platform this gives null, so nothing writes.
StudioSession? openStudioSession(
  String folder,
  ValueListenable<StudioLayer> layer,
) {
  final desktop = switch (defaultTargetPlatform) {
    TargetPlatform.macOS ||
    TargetPlatform.linux ||
    TargetPlatform.windows => true,
    _ => false,
  };
  if (!desktop) return null;
  return StudioSession(
    layer: layer,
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
  StudioLayer apply(StudioChange change) {
    final store = _open;
    if (change.cells.isNotEmpty) store.write(change.cells);
    final removed = [
      for (final MapEntry(key: id, value: clip) in change.clips.entries)
        if (clip == null) id,
    ];
    if (removed.isNotEmpty) store.removeClips(removed);
    for (final clip in change.clips.values.nonNulls) {
      final source = change.audio[clip.sound.hash];
      if (source != null) {
        store.addClip(clip, source: File(source), folder: folder);
        continue;
      }
      store.putClips([clip], sounds: [clip.sound]);
    }
    for (final source in change.audio.values) {
      final file = File(source);
      if (file.existsSync() && file.path.startsWith(_takes)) file.deleteSync();
    }
    store.refresh();
    return store.layer;
  }

  String get _takes => "$folder/build/studio_takes";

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

  final _sources = <String, Future<AudioSource>>{};
  final _playing = <SoundHandle>[];
  final _fades = <Timer>[];
  Future<void>? _ready;
  int _generation = 0;

  SoLoud get _soloud => SoLoud.instance;

  Future<void> _init() => _ready ??= _soloud.isInitialized
      ? Future.value()
      : _soloud.init(sampleRate: 48000, bufferSize: 1024);

  Future<AudioSource> _source(StudioSound sound) =>
      _sources[sound.hash] ??= _soloud.loadFile("$folder/${sound.file}");

  @override
  Future<void> play(List<ClipPlay> plays) async {
    final generation = ++_generation;
    await _init();
    final sources = await Future.wait([
      for (final play in plays) _source(play.placed.clip.sound),
    ]);
    if (generation != _generation) return;
    _stopNow();
    if (plays.isEmpty) return;
    final rate = _soloud.sampleRate;
    final group = _soloud.createVoiceGroup();
    for (final (index, play) in plays.indexed) {
      final handle = _soloud.play(
        sources[index],
        paused: true,
        volume: play.volume,
      );
      _soloud
        ..seek(handle, play.seek)
        ..setDelaySamples(handle, play.delay.inMicroseconds * rate ~/ 1000000)
        ..scheduleStop(handle, play.delay + play.plays);
      _playing.add(handle);
      if (play.fadeAfter case final fade?) {
        _fades.add(
          Timer(fade, () {
            if (_soloud.getIsValidVoiceHandle(handle)) {
              _soloud.fadeVolume(handle, 0, ClipTrack.handover);
            }
          }),
        );
      }
    }
    _soloud
      ..addVoicesToGroup(group, _playing)
      ..setPause(group, false)
      ..destroyVoiceGroup(group);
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
    for (final source in _sources.values) {
      unawaited(source.then(_soloud.disposeSource, onError: (_) {}));
    }
    _sources.clear();
  }
}

/// Records voice takes as 16 bit mono WAV at 48 kHz with the system's
/// microphone.
class MicrophoneRecorder implements StudioRecorder {
  final _recorder = AudioRecorder();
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
    final path = await _recorder.stop();
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() <= 44) return null;
    return path;
  }

  @override
  Future<void> dispose() async {
    await _amplitude?.cancel();
    await _level.close();
    await _recorder.dispose();
  }
}
