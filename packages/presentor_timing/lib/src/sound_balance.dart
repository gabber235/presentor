import "dart:math";

import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_sound.dart";

/// How loud the sounds and the music of a talk play against its voice, the
/// one rule the studio, its previews and a film follow. Nothing in it is a
/// fixed gain: a sound is brought from its own measured loudness to a
/// distance under the voice, so a loud recording is turned down, a quiet one
/// up, and both follow the voice of another recording. Each clip keeps one
/// level for as long as it plays.
///
/// An effect sits [briefUnder] below the voice when it is brief and
/// [longUnder] when it lasts, since a sound that goes on hides more of what
/// is said than a click. Music sits [musicUnder] below it. Effects that
/// play over each other share that room ([shared]).
@immutable
class SoundBalance {
  /// The balance against a voice of [voice] LUFS, or of a talk without a
  /// measured voice.
  const SoundBalance({this.voice});

  /// The balance against the recordings on the voice and narration tracks
  /// of [clips]: their mean power, a longer one counting for more. It is of
  /// the recordings themselves, not of the gain or mute of their clips, so
  /// turning the voice up lifts it over the other sounds.
  factory SoundBalance.of(Iterable<StudioClip> clips) {
    var power = 0.0;
    var seconds = 0.0;
    for (final clip in clips) {
      if (clip.track.levelled) continue;
      if (clip.sound case TalkSound(:final sound)) {
        final loudness = sound.loudness;
        if (loudness == null) continue;
        final length =
            (clip.toIn(sound) - clip.fromIn(sound)).inMicroseconds / 1000000;
        power += length * pow(10, loudness / 10);
        seconds += length;
      }
    }
    return SoundBalance(
      voice: seconds == 0 ? null : 10 * log(power / seconds) / ln10,
    );
  }

  /// How far below the voice an effect of up to [brief] plays, in decibels.
  static const briefUnder = 7.0;

  /// How far below the voice an effect of [long] or more plays, in decibels.
  static const longUnder = 10.0;

  /// How far below the voice music plays, in decibels.
  static const musicUnder = 6.0;

  /// The longest effect that counts as brief.
  static final brief = 500.ms;

  /// The shortest effect that counts as long.
  static final long = 3.seconds;

  /// The most an effect is turned down for the ones it plays with.
  static const mostShared = 6.0;

  /// The loudness of the voice, in LUFS of short term loudness, or null for
  /// a talk whose voice is not there or was never measured. Everything is
  /// then evened to [StudioSound.evenedLoudness].
  final double? voice;

  /// The level, in decibels, at which [sound] plays on [track] for [plays],
  /// or for as long as it sounds. A pick adds its [importance]. The voice
  /// tracks play as recorded, and so does a sound never measured. No level
  /// lifts the peak of a sound above [StudioSound.peakCeiling].
  double levelOf(
    StudioSound sound,
    ClipTrack track, {
    Duration? plays,
    SoundImportance importance = SoundImportance.normal,
  }) => switch (track) {
    ClipTrack.voice || ClipTrack.narration => 0,
    ClipTrack.music => sound.levelAt(importance, to: _under(musicUnder)),
    ClipTrack.sound || ClipTrack.pick => sound.levelAt(
      importance,
      to: _under(_effectUnder(plays ?? sound.end - sound.start)),
    ),
  };

  double _under(double distance) => switch (voice) {
    final voice? => voice - distance,
    null => StudioSound.evenedLoudness,
  };

  static double _effectUnder(Duration plays) {
    if (plays <= brief) return briefUnder;
    if (plays >= long) return longUnder;
    final part =
        log(plays.inMicroseconds / brief.inMicroseconds) /
        log(long.inMicroseconds / brief.inMicroseconds);
    return briefUnder + (longUnder - briefUnder) * part;
  }

  /// [placed], in the order they start, with each effect turned down for
  /// the effects it plays over, so together they stay about as far under the
  /// voice as one does alone: two that sound as one lose 3 dB each. A click
  /// within a long sweep hardly counts, and a muted clip not at all. Without
  /// a [voice] every clip keeps its level.
  List<PlacedClip> shared(List<PlacedClip> placed) {
    if (voice == null) return placed;
    final weights = <PlacedClip, double>{};
    final sounding = <PlacedClip>[];
    for (final clip in placed) {
      if (clip.clip.muted || !_isEffect(clip)) continue;
      sounding.removeWhere((before) => before.end <= clip.start);
      for (final before in sounding) {
        final until = before.end < clip.end ? before.end : clip.end;
        final longer = before.played > clip.played ? before : clip;
        final part =
            (until - clip.start).inMicroseconds /
            max(1, longer.played.inMicroseconds);
        weights[before] = (weights[before] ?? 0) + part;
        weights[clip] = (weights[clip] ?? 0) + part;
      }
      sounding.add(clip);
    }
    if (weights.isEmpty) return placed;
    return [
      for (final clip in placed)
        switch (weights[clip]) {
          null => clip,
          final weight => clip.atLevel(
            clip.level - min(mostShared, 10 * log(1 + weight) / ln10),
          ),
        },
    ];
  }

  static bool _isEffect(PlacedClip clip) =>
      (clip.clip.track == ClipTrack.sound ||
          clip.clip.track == ClipTrack.pick) &&
      clip.sound.loudness != null;

  @override
  bool operator ==(Object other) =>
      other is SoundBalance && other.voice == voice;

  @override
  int get hashCode => voice.hashCode;

  @override
  String toString() => "SoundBalance(voice: $voice)";
}
