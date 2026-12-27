import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/standalone/sound_bundle.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/scheduled_voice.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:web/web.dart";

/// Plays the sound of a talk in a browser, on the audio thread of the page,
/// so it plays on while a slide is drawn.
///
/// A browser keeps a page silent until its visitor touches it or presses a
/// key. Until then the sounds of the talk run on unheard, and from that
/// moment on what should sound by then does, from where it should be.
class WebSound
    implements
        LiveSoundOutput,
        VoiceEngine<AudioBuffer, WebVoice> {
  /// Plays the audio in [folders], whose addresses [files] gives by path.
  WebSound(this.folders, {required this.files});

  /// The folders of the talk and of the sound library among the assets.
  final AudioFolders folders;

  /// The address of each audio file by its path in [folders].
  final Map<String, String> files;

  static final _speakers = _Speakers();

  late final _sources = SoundLoads<AudioBuffer>(
    folders,
    prepare: (placed) async => _pathOf(placed),
    load: _load,
    exists: (_) => true,
  );
  final _levels = <LiveSoundPart, double>{};
  final _parts = <LiveSoundPart, GainNode>{};
  bool _isClosed = false;

  String _pathOf(PlacedClip placed) =>
      SoundBundle.forBrowsers(folders.pathOf(placed));

  Future<AudioBuffer> _load(String path) async {
    final address = files[path];
    if (address == null) throw StateError("this page lacks it");
    final response = await window.fetch(address.toJS).toDart;
    if (!response.ok) throw StateError("the site says ${response.status}");
    return _speakers.decode(await response.arrayBuffer().toDart);
  }

  AudioNode _nodeOf(LiveSoundPart part) =>
      _parts[part] ??= _speakers.input(_levels[part] ?? 1);

  @override
  Duration get clock => _speakers.clock;

  @override
  Duration get now => _speakers.clock;

  @override
  bool get isClosed => _isClosed;

  @override
  void setVolume(LiveSoundPart part, double gain) {
    _levels[part] = gain;
    final node = _parts[part];
    if (node == null) return;
    node.gain.setTargetAtTime(gain, _speakers.time, 0.01);
  }

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {
    if (_isClosed) return;
    await Future.wait([for (final clip in clips) _sources.of(clip)]);
  }

  @override
  bool has(PlacedClip clip) => files.containsKey(_pathOf(clip));

  @override
  Future<bool> load(PlacedClip clip) async =>
      !_isClosed && await sourceOf(clip) != null;

  @override
  Future<AudioBuffer?> sourceOf(PlacedClip clip) async {
    final source = await _sources.of(clip);
    await _speakers.heard;
    return source;
  }

  @override
  LiveVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop = false,
  }) => ScheduledVoice(this, clip, part: part, delay: delay, loop: loop);

  @override
  WebVoice schedule(
    AudioBuffer source,
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration start,
    required Duration elapsed,
  }) {
    final isLate = elapsed >= mix.delay;
    final left = isLate ? mix.resumeAfter(elapsed - mix.delay) : mix;
    return WebVoice._(
      _speakers,
      source,
      left,
      into: _nodeOf(part),
      at: start + (isLate ? elapsed : mix.delay),
    )..follow(left.fades);
  }

  @override
  bool isAlive(WebVoice handle) => handle.isAlive;

  @override
  void end(WebVoice handle, {required Duration fade}) =>
      handle.stop(fade: fade);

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
    return WebVoice._(_speakers, source, mix, into: _nodeOf(part), at: at);
  }

  @override
  Future<void> dispose() async {
    _isClosed = true;
    await _sources.drain();
    _sources.clear();
    for (final node in _parts.values) {
      node.disconnect();
    }
    _parts.clear();
  }
}

/// One start of an audio file in a [WebSound], with a volume of its own.
class WebVoice implements LiveBedVoice {
  WebVoice._(
    this._speakers,
    AudioBuffer source,
    ClipMix mix, {
    required AudioNode into,
    required this.at,
  }) : _volume = mix.volume,
       _level = _Ramp.held(mix.volume * mix.startsAt) {
    _gain.gain.value = mix.volume * mix.startsAt;
    _gain.connect(into);
    _node
      ..buffer = source
      ..onended = ((Event _) => _finish()).toJS
      ..connect(_gain)
      ..start(_speakers.timeOf(at), mix.seek.inSecondsExactly);
    _node.stop(_speakers.timeOf(at + mix.plays));
  }

  /// When it starts, on the clock of the page.
  final Duration at;

  final _Speakers _speakers;
  final double _volume;
  late final AudioBufferSourceNode _node = _speakers.context
      .createBufferSource();
  late final GainNode _gain = _speakers.context.createGain();
  _Ramp _level;
  final _later = <_Ramp>[];

  /// Whether it still sounds or waits for its start.
  bool isAlive = true;

  void _finish() {
    isAlive = false;
    _node.disconnect();
    _gain.disconnect();
  }

  /// Plays [fades], which start when it does.
  void follow(Iterable<ClipFade> fades) {
    for (final fade in fades) {
      final ramp = _Ramp(
        from: _volume * fade.from,
        to: _volume * fade.to,
        start: at + fade.after,
        end: at + fade.end,
      );
      _later.add(ramp);
      _schedule(ramp);
    }
  }

  void _schedule(_Ramp ramp) {
    _gain.gain.setValueAtTime(ramp.from, _speakers.timeOf(ramp.start));
    if (ramp.end <= ramp.start) {
      _gain.gain.setValueAtTime(ramp.to, _speakers.timeOf(ramp.start));
      return;
    }
    _gain.gain.linearRampToValueAtTime(ramp.to, _speakers.timeOf(ramp.end));
  }

  /// Has it go to [volume] from as loud as it is now, over [over].
  void _goTo(double volume, Duration over) {
    final now = _speakers.clock;
    for (final ramp in _later) {
      if (ramp.start <= now) _level = ramp;
    }
    _later.clear();
    _level = _Ramp(
      from: _level.at(now),
      to: volume,
      start: now,
      end: now + over,
    );
    _gain.gain.cancelScheduledValues(0);
    _schedule(_level);
  }

  @override
  void fadeTo(double level, {required Duration over}) {
    if (isAlive) _goTo(_volume * level, over);
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    if (!isAlive) return;
    if (_speakers.clock < at) {
      _node.stop();
      return _finish();
    }
    final over = fade > _click ? fade : _click;
    _goTo(0, over);
    _node.stop(_speakers.timeOf(_speakers.clock + over));
  }

  /// The shortest fade that does not click.
  static final _click = 5.ms;
}

/// A straight change of volume on the clock of the page.
class _Ramp {
  const _Ramp({
    required this.from,
    required this.to,
    required this.start,
    required this.end,
  });

  const _Ramp.held(double level)
    : this(from: level, to: level, start: Duration.zero, end: Duration.zero);

  final double from;
  final double to;
  final Duration start;
  final Duration end;

  double at(Duration time) {
    if (time >= end) return to;
    if (time <= start) return from;
    return from + (to - from) * ((time - start) / (end - start));
  }
}

/// The one way out for the sound of the page, which the browser keeps shut
/// until its visitor does something.
class _Speakers {
  _Speakers() {
    for (final event in const [
      "pointerdown",
      "pointerup",
      "touchend",
      "click",
      "keydown",
    ]) {
      window.addEventListener(
        event,
        ((Event _) => _open()).toJS,
        AddEventListenerOptions(capture: true, passive: true),
      );
    }
    if (_wasTouched) _open();
  }

  /// As many as the studio renders, so nothing is stretched twice.
  static const _rate = 48000;

  final _since = Stopwatch()..start();
  final _heard = Completer<void>();
  AudioContext? _context;
  late final DynamicsCompressorNode _limiter;
  Duration _lead = Duration.zero;

  static bool get _wasTouched =>
      window.navigator
          .getProperty<JSObject?>("userActivation".toJS)
          ?.getProperty<JSBoolean?>("hasBeenActive".toJS)
          ?.toDart ??
      false;

  /// Done once the browser lets the page be heard.
  Future<void> get heard => _heard.future;

  /// What plays, from [heard] on.
  AudioContext get context => _context!;

  /// The time since the page asked for sound first. From [heard] on it is
  /// the clock of the audio, so what is placed on it plays on the sample.
  Duration get clock =>
      _heard.isCompleted ? _lead + _timeOn(context) : _since.elapsed;

  /// The time of the audio itself, in seconds, as its nodes ask for.
  double get time => context.currentTime;

  /// [moment] on the [clock] in the time of the audio, or now for one past.
  double timeOf(Duration moment) =>
      max(time, (moment - _lead).inSecondsExactly);

  static Duration _timeOn(BaseAudioContext context) =>
      Duration(microseconds: (context.currentTime * 1e6).round());

  void _open() {
    if (_context case final context?) {
      if (context.state != "running") _resume(context);
      return;
    }
    _playThroughSilentSwitch();
    final context = _context = AudioContext(
      AudioContextOptions(sampleRate: _rate),
    );
    _limiter = _limiterOn(context);
    context.onstatechange = ((Event _) => _changed(context)).toJS;
    _resume(context);
    _changed(context);
  }

  void _resume(AudioContext context) => unawaited(
    context.resume().toDart.then(
      (_) => _changed(context),
      onError: (Object error) => debugPrint("sound: still shut: $error"),
    ),
  );

  void _changed(AudioContext context) {
    if (_heard.isCompleted || context.state != "running") return;
    _lead = _since.elapsed - _timeOn(context);
    _heard.complete();
  }

  /// Has an iPhone play the talk like a film, also with its switch on silent.
  static void _playThroughSilentSwitch() => window.navigator
      .getProperty<JSObject?>("audioSession".toJS)
      ?.setProperty("type".toJS, "playback".toJS);

  /// Lowers only the moments sounds that play together would go over
  /// [StudioSound.peakCeiling]. The node lifts everything a little to make up
  /// for that, which the gain behind it takes off again.
  static DynamicsCompressorNode _limiterOn(AudioContext context) {
    const ratio = 20.0;
    const lift = -StudioSound.peakCeiling * (1 - 1 / ratio) * 0.6;
    final level = context.createGain()
      ..gain.value = pow(10, -lift / 20).toDouble()
      ..connect(context.destination);
    return context.createDynamicsCompressor()
      ..threshold.value = StudioSound.peakCeiling
      ..knee.value = 0
      ..ratio.value = ratio
      ..attack.value = 0.001
      ..release.value = 0.1
      ..connect(level);
  }

  /// A way in at [gain].
  GainNode input(double gain) => context.createGain()
    ..gain.value = gain
    ..connect(_limiter);

  /// The samples of the audio file in [bytes], also before [heard].
  Future<AudioBuffer> decode(JSArrayBuffer bytes) =>
      OfflineAudioContext(2.toJS, 1, _rate).decodeAudioData(bytes).toDart;
}

extension on Duration {
  double get inSecondsExactly => inMicroseconds / 1e6;

  double operator /(Duration other) => inMicroseconds / other.inMicroseconds;
}
