import "dart:async";
import "dart:io";
import "dart:isolate";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/playback.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/scheduled_voice.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_studio/presentor_studio.dart";

Future<String> _pitched(AudioFolders folders, PlacedClip placed) async {
  final path = folders.pathOf(placed);
  if (File(path).existsSync()) return path;
  return Isolate.run(() => folders.readyPathOf(placed));
}

Future<String> _previewWav(String source, String destination) async {
  final output = File(destination);
  if (output.existsSync()) return destination;
  await output.parent.create(recursive: true);
  final folder = await output.parent.createTemp("decode_");
  final wav = File(p.join(folder.path, "audio.wav"));
  try {
    final result = await Process.run("ffmpeg", [
      "-nostdin",
      "-loglevel",
      "error",
      "-protocol_whitelist",
      "file,pipe",
      "-i",
      source,
      "-map",
      "0:a:0",
      "-ar",
      "48000",
      "-c:a",
      "pcm_s16le",
      wav.path,
    ]);
    if (result.exitCode != 0) {
      throw FormatException("Cannot decode ${p.basename(source)}");
    }
    if (!output.existsSync()) await wav.rename(destination);
    return destination;
  } finally {
    await folder.delete(recursive: true);
  }
}

/// Plays the first voices as a group and schedules later starts against
/// the same SoLoud clock, keeping distant effects out of the voice pool.
class SoloudStudioAudio
    implements
        TakeAudioOutput,
        LiveSoundOutput,
        VoiceEngine<AudioSource, SoundHandle> {
  /// Plays the audio files in [folders], the talk's and the library's.
  SoloudStudioAudio(this.folders);

  /// The folders of the talk and of the sound library.
  final AudioFolders folders;

  @override
  StudioAudio forFolders(AudioFolders folders) => SoloudStudioAudio(folders);

  final _decoding = <String, Future<String>>{};
  final _streamed = <String>{};

  Future<String> _source(PlacedClip placed) async {
    final source = folders.sourceOf(placed);
    final sound = placed.sound;
    if (const {"wav", "mp3", "flac", "ogg"}.contains(sound.format)) {
      return source;
    }
    final destination = p.join(
      folders.talk,
      "build",
      "studio_preview",
      "${sound.hash}.wav",
    );
    final pending = _decoding[source];
    if (pending != null) return pending;
    try {
      return await (_decoding[source] = _previewWav(source, destination));
    } finally {
      unawaited(_decoding.remove(source));
    }
  }

  Future<String> _prepare(PlacedClip placed) async {
    final path = placed.rendered
        ? await _pitched(folders, placed)
        : await _source(placed);
    if (placed.sound.length >= 1.minutes) _streamed.add(path);
    return path;
  }

  late final _sources = SoundLoads<AudioSource>(
    folders,
    prepare: _prepare,
    load: (path) async {
      await _init();
      return _soloud.loadFile(
        path,
        mode: _streamed.contains(path) ? LoadMode.disk : LoadMode.memory,
      );
    },
    exists: (path) => File(path).existsSync(),
  );
  final _playing = <SoundHandle>[];
  Timer? _refill;

  /// What starts the next fade of a voice.
  final _fading = <SoundHandle, Timer>{};
  bool _disposed = false;
  Future<void>? _ready;
  int _generation = 0;

  SoLoud get _soloud => SoLoud.instance;

  Future<void> _init() =>
      _ready ??= _start().catchError((Object error, StackTrace stack) {
        _ready = null;
        Error.throwWithStackTrace(error, stack);
      });

  /// Starts the engine with a limiter on its whole output at
  /// [StudioSound.peakCeiling], as the film's mix has: it lowers only the
  /// moments sounds that play together would go over it, with no drive of
  /// its own.
  Future<void> _start() async {
    if (!_soloud.isInitialized) {
      await _soloud.openPlayback();
    }
    final limiter = _soloud.filters.limiterFilter;
    if (!limiter.isActive) limiter.activate();
    limiter.threshold.value = 0;
    limiter.outputCeiling.value = StudioSound.peakCeiling;
  }

  /// Auditions [length] of a temporary download from [from] on, [gain]
  /// decibels over how it was recorded, without adding it to the source
  /// cache, alone or with [talk].
  Future<void> previewFile(
    String path,
    Duration from,
    Duration length,
    double gain,
    StudioBackdrop? talk,
  ) async {
    if (_disposed) return;
    final generation = ++_generation;
    await _init();
    if (generation != _generation) return;
    _stopNow();
    final source = await _soloud.loadFile(
      path,
      mode: length >= 1.minutes ? LoadMode.disk : LoadMode.memory,
      autoDispose: true,
    );
    try {
      if (generation == _generation) {
        await _over(
          talk,
          source,
          generation,
          from: from,
          length: length,
          gain: gain,
        );
      }
    } on Object {
      await _soloud.disposeSource(source);
      rethrow;
    }
    if (generation != _generation) await _soloud.disposeSource(source);
  }

  /// Plays [length] of [source] from [from] on, over [talk] when it is given,
  /// on the clock of its clips.
  Future<void> _over(
    StudioBackdrop? talk,
    AudioSource source,
    int generation, {
    required Duration length,
    required double gain,
    Duration from = Duration.zero,
  }) async {
    final start = talk == null
        ? null
        : (await _begin(talk.clips, generation, spare: 1)).origin + talk.lead;
    if (generation != _generation) return;
    final volume = pow(10, gain / 20).toDouble();
    final handle = start == null
        ? _soloud.play(source, paused: true, volume: volume)
        : _soloud.playScheduled(
            source,
            start,
            duration: length,
            volume: volume,
          );
    _playing.add(handle);
    if (from > Duration.zero) _soloud.seek(handle, from);
    _soloud.setPanAbsolute(handle, 1, 1);
    if (start != null) return;
    _soloud
      ..setPause(handle, false)
      ..scheduleStop(handle, length);
  }

  /// How much of a stream has to be in before it sounds.
  static final _ahead = 300.ms;

  /// How much of a stream is decoded before it is heard. Decoded audio is
  /// many times larger than what comes in, so the rest waits.
  static final _decoded = 30.seconds;

  /// Auditions [length] of an audio file of which the [bytes] still come in,
  /// [gain] decibels over how it was recorded, alone or with [talk], and
  /// returns once that plays. It takes [bytes] as it plays them.
  ///
  /// Throws what [bytes] throws before there is enough to hear.
  Future<void> previewStream(
    Stream<Uint8List> bytes,
    Duration length,
    double gain,
    StudioBackdrop? talk,
  ) async {
    if (_disposed) return;
    final generation = ++_generation;
    await _init();
    if (generation != _generation) return;
    _stopNow();
    final sounds = Completer<void>();
    unawaited(
      _feed(bytes, length, gain, talk, generation, sounds).then(
        (_) {
          if (!sounds.isCompleted) sounds.complete();
        },
        onError: (Object error) {
          if (!sounds.isCompleted) return sounds.completeError(error);
          debugPrint("studio: a preview stopped coming in: $error");
        },
      ),
    );
    await sounds.future;
  }

  Future<void> _feed(
    Stream<Uint8List> bytes,
    Duration length,
    double gain,
    StudioBackdrop? talk,
    int generation,
    Completer<void> sounds,
  ) async {
    final source = _soloud.setBufferStream(
      format: BufferType.auto,
      bufferingType: BufferingType.released,
      bufferingTimeNeeds: _ahead.inMicroseconds / 1.seconds.inMicroseconds,
      autoDispose: true,
    );
    Future<void> start() async {
      await _over(talk, source, generation, length: length, gain: gain);
      if (generation == _generation) sounds.complete();
    }

    try {
      await for (final chunk in bytes) {
        if (generation != _generation) return;
        _soloud.addAudioDataStream(source, chunk);
        final ready = _soloud.getLength(source);
        if (!sounds.isCompleted && ready >= _ahead) await start();
        while (generation == _generation &&
            _soloud.getLength(source) - _soloud.getStreamTimeConsumed(source) >
                _decoded) {
          await Future<void>.delayed(500.ms);
        }
      }
      if (generation != _generation) return;
      _soloud.setDataIsEnded(source);
      if (!sounds.isCompleted) await start();
    } finally {
      if (!sounds.isCompleted) await _soloud.disposeSource(source);
    }
  }

  /// Plays [plays] together. Each voice plays at unity on both sides
  /// (`setPanAbsolute` 1, 1), as the film mixes a mono sound whole on both
  /// sides and a stereo one with its own sides: SoLoud's own pan would
  /// play a voice at the centre 3 dB quieter on each side.
  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    if (_disposed) return const [];
    final generation = ++_generation;
    if (_soloud.isInitialized) _stopNow();
    if (plays.isEmpty) return const [];
    await _init();
    if (generation != _generation) return const [];
    return (await _begin(plays, generation)).missing;
  }

  /// Starts [plays] together and gives when that was on the engine's clock,
  /// with the sounds that could not be loaded. It leaves room for [spare]
  /// voices beside them.
  Future<({List<StudioSound> missing, Duration origin})> _begin(
    List<ClipMix> plays,
    int generation, {
    int spare = 0,
  }) async {
    ({List<StudioSound> missing, Duration origin}) begun([
      Iterable<StudioSound> missing = const [],
      Duration? origin,
    ]) =>
        (missing: missing.toList(), origin: origin ?? _soloud.getEngineTime());
    if (plays.isEmpty) return begun();
    final loaded = await Future.wait([
      for (final play in plays) _sources.of(play.placed),
    ]);
    if (generation != _generation) return begun();
    final missing = <StudioSound>{};
    final sources = <ClipMix, AudioSource>{};
    for (final (index, play) in plays.indexed) {
      final source = loaded[index];
      if (source == null) {
        missing.add(play.placed.sound);
      } else {
        sources[play] = source;
      }
    }
    final queue = StudioPlaybackQueue(sources.keys);
    final capacity = queue.capacity + spare;
    if (capacity > 1023) {
      throw StateError("Too many overlapping audio clips to preview.");
    }
    if (_soloud.getMaxActiveVoiceCount() < capacity) {
      _soloud.setMaxActiveVoiceCount(capacity);
    }
    final rate = _soloud.sampleRate;
    final first = <ClipMix, SoundHandle>{};
    for (final play in queue.take(Duration.zero)) {
      final handle = _soloud.play(
        sources[play]!,
        paused: true,
        volume: play.volume * play.startsAt,
      );
      if (handle.id <= 0) {
        missing.add(play.placed.sound);
        continue;
      }
      _playing.add(handle);
      _soloud
        ..setPanAbsolute(handle, 1, 1)
        ..seek(handle, play.seek)
        ..setDelaySamples(handle, play.delayIn(rate));
      first[play] = handle;
    }
    if (_playing.isEmpty) return begun(missing);
    final group = _soloud.createVoiceGroup();
    _soloud.addVoicesToGroup(group, _playing);
    final origin = _soloud.getEngineTime();
    _soloud
      ..setPause(group, false)
      ..destroyVoiceGroup(group);
    for (final entry in first.entries) {
      final start = origin + entry.key.delay;
      _soloud.stopScheduled(entry.value, start + entry.key.plays);
      _fade(entry.value, entry.key, start);
    }

    void refill() {
      if (_disposed || generation != _generation || !_soloud.isInitialized) {
        return;
      }
      final elapsed = _soloud.getEngineTime() - origin;
      _playing.removeWhere((handle) => !_soloud.getIsValidVoiceHandle(handle));
      for (final play in queue.take(elapsed)) {
        try {
          _schedule(sources[play]!, play, origin, elapsed);
        } on Object catch (error) {
          debugPrint(
            "studio: cannot schedule ${play.placed.sound.name}: $error",
          );
        }
      }
      if (queue.refillAfter(elapsed) case final wait?) {
        _refill = Timer(wait, refill);
      }
    }

    if (queue.refillAfter(Duration.zero) case final wait?) {
      _refill = Timer(wait, refill);
    }
    return begun(missing, origin);
  }

  SoundHandle _schedule(
    AudioSource source,
    ClipMix play,
    Duration origin,
    Duration elapsed, {
    int busId = 0,
  }) {
    final late = elapsed >= play.delay;
    final start = origin + (late ? elapsed : play.delay);
    final remaining = late ? play.resumeAfter(elapsed - play.delay) : play;
    final volume = remaining.volume * remaining.startsAt;
    final handle = late
        ? _soloud.play(source, paused: true, volume: volume, busId: busId)
        : _soloud.playScheduled(
            source,
            start,
            busId: busId,
            duration: remaining.plays,
            volume: volume,
          );
    if (handle.id <= 0) throw StateError("No audio voice available");
    try {
      _soloud.setPanAbsolute(handle, 1, 1);
      if (remaining.seek > Duration.zero) _soloud.seek(handle, remaining.seek);
      _fade(handle, remaining, start);
      if (late) {
        _soloud
          ..stopScheduled(handle, start + remaining.plays)
          ..setPause(handle, false);
      }
      _playing
        ..removeWhere((handle) => !_soloud.getIsValidVoiceHandle(handle))
        ..add(handle);
      return handle;
    } on Object {
      unawaited(_soloud.stop(handle));
      rethrow;
    }
  }

  /// How many voices a talk that is presented may have at once, those that
  /// wait for their moment too.
  static const _liveVoices = 128;

  final _levels = <LiveSoundPart, double>{};
  final _buses = <LiveSoundPart, Bus>{};

  int _busId(LiveSoundPart part) => _buses.putIfAbsent(part, () {
    final bus = _soloud.createMixingBus(name: part.name);
    final handle = bus.playOnEngine(volume: _levels[part] ?? 1);
    _soloud
      ..setPanAbsolute(handle, 1, 1)
      ..setInaudibleBehavior(handle, true, false);
    return bus;
  }).busId;

  @override
  void setVolume(LiveSoundPart part, double gain) {
    _levels[part] = gain;
    if (_buses[part]?.soundHandle case final handle?) {
      _soloud.fadeVolume(handle, gain, 20.ms);
    }
  }

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {
    if (_disposed) return;
    await Future.wait([for (final clip in clips) _sources.of(clip)]);
  }

  @override
  LiveVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop = false,
  }) {
    return ScheduledVoice(this, clip, part: part, delay: delay, loop: loop);
  }

  @override
  Duration get clock => _soloud.getEngineTime();

  @override
  bool get isClosed => _disposed;

  @override
  Future<AudioSource?> sourceOf(PlacedClip clip) => _sources.of(clip);

  @override
  SoundHandle schedule(
    AudioSource source,
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration start,
    required Duration elapsed,
  }) {
    _allowLiveVoices();
    return _schedule(source, mix, start, elapsed, busId: _busId(part));
  }

  @override
  bool isAlive(SoundHandle handle) =>
      _soloud.isInitialized && _soloud.getIsValidVoiceHandle(handle);

  @override
  void end(SoundHandle handle, {required Duration fade}) {
    _fading.remove(handle)?.cancel();
    if (fade <= Duration.zero) return unawaited(_soloud.stop(handle));
    _soloud
      ..fadeVolume(handle, 0, fade)
      ..scheduleStop(handle, fade);
  }

  void _allowLiveVoices() {
    if (_soloud.getMaxActiveVoiceCount() >= _liveVoices) return;
    _soloud.setMaxActiveVoiceCount(_liveVoices);
  }

  final _since = Stopwatch()..start();

  /// How far [now] is ahead of the clock of the engine, which starts later.
  late final Duration _engineLead = _since.elapsed - _soloud.getEngineTime();

  /// The engine's clock once it runs, going on from a clock of its own.
  @override
  Duration get now => _soloud.isInitialized
      ? _soloud.getEngineTime() + _engineLead
      : _since.elapsed;

  @override
  bool has(PlacedClip clip) => File(folders.sourceOf(clip)).existsSync();

  @override
  Future<bool> load(PlacedClip clip) async =>
      !_disposed && await _sources.of(clip) != null;

  @override
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  }) {
    final source = _sources.loadedOf(mix.placed);
    if (source == null) {
      throw StateError("${mix.placed.sound.name} is not loaded");
    }
    _allowLiveVoices();
    final volume = mix.volume * mix.startsAt;
    final handle = _soloud.playScheduled(
      source,
      at - _engineLead,
      busId: _busId(part),
      duration: mix.plays,
      volume: volume,
    );
    if (handle.id <= 0) throw StateError("No audio voice available");
    try {
      _soloud.setPanAbsolute(handle, 1, 1);
      if (mix.seek > Duration.zero) _soloud.seek(handle, mix.seek);
    } on Object {
      unawaited(_soloud.stop(handle));
      rethrow;
    }
    return _SoloudBedVoice(_soloud, handle, mix.volume);
  }

  /// Plays the fades of [play] from the one at [index] on, for a voice that
  /// starts at [start] on the engine's clock. A voice holds one fade at a
  /// time, so each is handed over once the one before it is done.
  void _fade(
    SoundHandle handle,
    ClipMix play,
    Duration start, [
    int index = 0,
  ]) {
    final fade = play.fades.elementAtOrNull(index);
    if (fade == null) return;
    final now = _soloud.getEngineTime();
    final begins = start + fade.after;
    final ends = start + fade.end;
    final from = begins > now ? begins : now;
    _soloud.fadeScheduled(
      handle,
      from,
      play.volume * fade.to,
      ends > from ? ends - from : Duration.zero,
    );
    if (index + 1 == play.fades.length) return;
    _fading[handle] = Timer(ends > now ? ends - now : Duration.zero, () {
      _fading.remove(handle);
      if (!_soloud.getIsValidVoiceHandle(handle)) return;
      _fade(handle, play, start, index + 1);
    });
  }

  void _stopNow() {
    _refill?.cancel();
    _refill = null;
    for (final timer in _fading.values) {
      timer.cancel();
    }
    _fading.clear();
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
    if (!File(folders.sourceOf(placed)).existsSync()) return null;
    try {
      return await _peaksIn(await _source(placed), count);
    } on Object catch (error) {
      debugPrint(
        "studio: cannot read the waveform of ${placed.sound.name}: $error",
      );
      return null;
    }
  }

  /// The peaks of the file at [path], as [peaks] gives those of a clip.
  Future<List<double>?> filePeaks(String path, int count) async {
    try {
      return await _peaksIn(path, count);
    } on Object catch (error) {
      debugPrint("studio: cannot read the waveform of a preview: $error");
      return null;
    }
  }

  Future<List<double>> _peaksIn(String path, int count) async {
    await _init();
    final samples = await _soloud.readSamplesFromFile(
      path,
      count,
      average: true,
    );
    final top = samples.fold<double>(0, (top, value) => max(top, value.abs()));
    if (top == 0) return List.filled(samples.length, 0);
    return [for (final value in samples) value.abs() / top];
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await stop();
    await _sources.drain();
    for (final bus in _buses.values) {
      await Future<void>.sync(bus.dispose);
    }
    _buses.clear();
    await Future.wait([
      for (final source in _sources.loaded) _soloud.disposeSource(source),
    ]);
    _sources.clear();
  }
}

/// A file of a bed [SoloudStudioAudio] plays, one voice of the engine, at
/// [_volume] when its level is 1.
class _SoloudBedVoice implements LiveBedVoice {
  _SoloudBedVoice(this._soloud, this._handle, this._volume);

  final SoLoud _soloud;
  final SoundHandle _handle;
  final double _volume;

  bool get _isValid =>
      _soloud.isInitialized && _soloud.getIsValidVoiceHandle(_handle);

  @override
  void fadeTo(double level, {required Duration over}) {
    if (_isValid) _soloud.fadeVolume(_handle, _volume * level, over);
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    if (!_isValid) return;
    if (fade <= Duration.zero) return unawaited(_soloud.stop(_handle));
    _soloud
      ..fadeVolume(_handle, 0, fade)
      ..scheduleStop(_handle, fade);
  }
}
