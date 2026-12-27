import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";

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

  /// The channel that most recently received each clip.
  final routes = <String, LiveSoundPart>{};

  /// Whether the player has released this output.
  bool disposed = false;

  /// Time since the output opened.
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
  Future<void> dispose() async => disposed = true;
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
