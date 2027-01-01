import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";

/// A silent output driven by the widget test clock.
class RecordingOutput implements LiveSoundOutput {
  /// Opens the recorder at time zero.
  RecordingOutput(this._clock) : _began = _clock();

  final DateTime Function() _clock;
  final DateTime _began;

  /// Every request in the order received, including stopped voices.
  final voices = <RecordedVoice>[];

  /// The current volume for each channel.
  final levels = <LiveSoundPart, double>{};

  /// Every file of a bed in the order received, including stopped ones.
  final beds = <RecordedBed>[];

  /// The channel that most recently received each clip, by its id, and each
  /// file of a bed, by the name of its sound.
  final routes = <String, LiveSoundPart>{};

  /// Whether the player has released this output.
  bool disposed = false;

  @override
  Duration get now => _clock().difference(_began);

  @override
  void setVolume(LiveSoundPart part, double gain) => levels[part] = gain;

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) async {}

  @override
  RecordedVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop = false,
  }) {
    routes[clip.clip.id] = part;
    final voice = RecordedVoice(this, clip, part, delay, loop);
    voices.add(voice);
    return voice;
  }

  @override
  bool has(PlacedClip clip) => true;

  @override
  Future<bool> load(PlacedClip clip) async => true;

  @override
  RecordedBed playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  }) {
    final bed = RecordedBed(this, mix, part, at);
    routes[bed.name] = part;
    beds.add(bed);
    return bed;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

/// One file of a bed, with every level it was brought to.
class RecordedBed implements LiveBedVoice {
  /// Records a file that starts [at] on the output clock.
  RecordedBed(this._output, this.mix, this.part, this.at)
    : level = mix.startsAt,
      _from = mix.startsAt,
      _since = at;

  final RecordingOutput _output;

  /// What was asked to play.
  final ClipMix mix;

  /// The channel carrying it.
  final LiveSoundPart part;

  /// Its start on the output clock.
  final Duration at;

  /// The levels it was brought to since its start.
  final levels = <double>[];

  /// The level it was last brought to.
  double level;

  /// Whether it was stopped.
  bool stopped = false;

  double _from;
  Duration _since;
  Duration _over = Duration.zero;

  /// The name of its sound.
  String get name => mix.placed.sound.name;

  /// How loud it is now, with its fades and without the mixer.
  double get gain {
    final now = _output.now;
    if (now < at || now >= at + mix.plays) return 0;
    if (now >= _since + _over) return level;
    return _from +
        (level - _from) *
            ((now - _since).inMicroseconds / _over.inMicroseconds);
  }

  @override
  void fadeTo(double level, {required Duration over}) {
    levels.add(level);
    _bring(level, over);
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    stopped = true;
    _bring(0, fade);
  }

  void _bring(double level, Duration over) {
    _from = gain;
    _since = _output.now;
    _over = over;
    this.level = level;
  }
}

/// One request, including the wait before a scheduled start.
class RecordedVoice implements LiveVoice {
  /// Records the requested start relative to the output clock.
  RecordedVoice(this._output, this.clip, this.part, this.delay, this.loop)
    : at = _output.now + delay;

  final RecordingOutput _output;

  /// The sound requested by the player.
  final PlacedClip clip;

  /// The channel carrying this sound.
  final LiveSoundPart part;

  /// Time to wait, or a negative offset into the clip.
  final Duration delay;

  /// Whether the sound repeats until stopped.
  final bool loop;

  /// Scheduled start on the output clock.
  final Duration at;
  Duration? _pausedAt;
  Duration _held = Duration.zero;

  /// The fade requested at stop, or null until then.
  Duration? faded;

  /// The Studio clip identifier.
  String get id => clip.clip.id;

  /// Whether the playhead is held.
  bool get paused => _pausedAt != null;

  /// Playback position, negative while the start is pending.
  Duration get into => (_pausedAt ?? _output.now) - at - _held;

  @override
  bool get started => into >= Duration.zero;

  @override
  bool get ended => faded != null || (!loop && into >= clip.played);

  @override
  void pause({Duration fade = Duration.zero}) => _pausedAt ??= _output.now;

  @override
  void resume() {
    if (_pausedAt case final time?) _held += _output.now - time;
    _pausedAt = null;
  }

  @override
  void stop({Duration fade = Duration.zero}) => faded = fade;
}
