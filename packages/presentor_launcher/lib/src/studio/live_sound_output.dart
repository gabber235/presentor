import "package:presentor/presentor.dart";

/// Plays the sound of a talk while it is presented: placed clips one by one,
/// as a presenter gets to them, and the files of its beds ([SoundBed]) on a
/// clock of its own.
abstract interface class LiveSoundOutput {
  /// Makes the audio of [clips] ready, so each plays at once when it is
  /// asked for.
  Future<void> prepare(Iterable<PlacedClip> clips);

  /// Plays [clip] after [delay], or from as far into it as a negative delay
  /// says; with [loop] again and again until it is stopped.
  LiveVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop,
  });

  /// The time on the clock of the output, which only runs forward.
  Duration get now;

  /// Whether the audio of [clip] is there to be loaded.
  bool has(PlacedClip clip);

  /// Loads the audio of [clip] and says whether it can be played.
  Future<bool> load(PlacedClip clip);

  /// Plays [mix], whose audio is loaded, from [at] on: from where in its
  /// sound the mix starts, at the level it starts at, until it ends. Its fades
  /// are left to [LiveBedVoice.fadeTo], since more may change on the way. Two
  /// that start at one [at] start on one sample.
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  });

  /// Scales current and future sounds of [part] by [gain], including beds.
  void setVolume(LiveSoundPart part, double gain);

  /// Lets go of every sound.
  Future<void> dispose();
}

/// One clip a [LiveSoundOutput] plays.
abstract interface class LiveVoice {
  /// Whether it sounds already.
  bool get started;

  /// Whether it played to its end or was stopped.
  bool get ended;

  /// Holds it where it is, silent after [fade], or before its start when it
  /// still waits for that. It keeps what it says of [started] and [ended].
  void pause({Duration fade});

  /// Goes on from where [pause] held it, with what was left of its wait. Does
  /// nothing to one that is not held.
  void resume();

  /// Stops it, over [fade] when it sounds already.
  void stop({Duration fade});
}

/// One file of a bed a [LiveSoundOutput] plays.
abstract interface class LiveBedVoice {
  /// Brings it to [level], a share of its volume, over [over].
  void fadeTo(double level, {required Duration over});

  /// Stops it, over [fade] when it sounds already.
  void stop({Duration fade});
}
