import "dart:math";

import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/studio_clip.dart";

/// How one placed clip sounds in a mix that starts at a moment of the
/// talk's clock: when it starts after the mix starts, where in its sound,
/// for how long, how loud, and when it fades out. The one plan both the
/// launcher's studio playback and a film's ffmpeg mix follow
/// ([ClipMixing.mixFrom]).
@immutable
class ClipMix {
  const ClipMix._({
    required this.placed,
    required this.delay,
    required this.seek,
    required this.plays,
    required this.fade,
    required this.cutBefore,
    required this.cutAfter,
  });

  /// How long a scrub sounds ([ClipMixing.scrubAt]).
  static final scrubLength = 120.ms;

  /// The clip and where it is placed.
  final PlacedClip placed;

  /// When it starts after the mix starts.
  final Duration delay;

  /// Where in its sound it starts: its cut in, and as far into it as it got
  /// when it was already sounding when the mix started.
  final Duration seek;

  /// How long it sounds.
  final Duration plays;

  /// How it fades out, since a later clip of its track took over; null
  /// when it plays to its end.
  final ClipFade? fade;

  /// How much of it lies before the mix starts and is not heard.
  final Duration cutBefore;

  /// How much of it lies after the mix ends and is not heard.
  final Duration cutAfter;

  /// Resumes [late] into the audible part of this clip, preserving its
  /// original end and any music handover already in progress.
  ClipMix resumeAfter(Duration late) {
    if (late.isNegative || late >= plays) {
      throw RangeError.range(late.inMicroseconds, 0, plays.inMicroseconds - 1);
    }
    return ClipMixing._mixOf(
      placed,
      placed.start + cutBefore + late,
      placed.end - cutAfter,
    )!;
  }

  /// Where in its sound it stops.
  Duration get seekEnd => seek + plays;

  /// Its gain, in decibels: its clip's and, for a pick, its level
  /// ([PlacedClip.gain]).
  double get gain => placed.gain;

  /// Its gain as a linear volume, 1 at 0 dB.
  double get volume => pow(10, gain / 20).toDouble();

  /// [delay] in samples at [rate] samples a second, to the nearest one.
  int delayIn(int rate) => (delay.inMicroseconds * rate / 1000000).round();
}

/// How a clip in a mix fades out to silence, the one way both the studio's
/// playback and a film's mix read it: [after] it starts in the mix, from
/// [from] of its volume, over [length]. A mix that starts inside the
/// handover ([ClipTrack.handover]) fades at once from as loud as the clip
/// is there, over what is left of it, so it reaches silence where the clip
/// ends; one that starts before fades from full volume over the whole
/// handover.
@immutable
class ClipFade {
  /// A fade [after] the clip starts, from [from] of its volume, over
  /// [length].
  const ClipFade({
    required this.after,
    required this.from,
    required this.length,
  });

  /// When it starts to fade, after the clip starts in the mix.
  final Duration after;

  /// The share of the clip's volume it fades from: 1 at the start of the
  /// handover, less once inside it.
  final double from;

  /// How long it fades, to silence.
  final Duration length;

  @override
  bool operator ==(Object other) =>
      other is ClipFade &&
      other.after == after &&
      other.from == from &&
      other.length == length;

  @override
  int get hashCode => Object.hash(after, from, length);

  @override
  String toString() => "ClipFade(after: $after, from: $from, length: $length)";
}

/// The mix of placed clips, as the studio plays them and a film mixes them.
extension ClipMixing on Iterable<PlacedClip> {
  /// Every clip that sounds after [from] and before [until] (or to its end
  /// when [until] is null), on a mix that starts at [from]: a clip already
  /// sounding at [from] starts at once, from as far into its sound as it
  /// got, and one sounding past [until] stops there.
  List<ClipMix> mixFrom(Duration from, {Duration? until}) => [
    for (final placed in this) ?_mixOf(placed, from, until),
  ];

  /// The clips that sound at [at], each for [length] from there, as a scrub
  /// of the playhead plays them.
  List<ClipMix> scrubAt(Duration at, {Duration? length}) => [
    for (final placed in this)
      if (placed.start <= at)
        ?_mixOf(placed, at, at + (length ?? ClipMix.scrubLength)),
  ];

  static ClipMix? _mixOf(PlacedClip placed, Duration from, Duration? until) {
    if (placed.clip.muted) return null;
    final starts = placed.start > from ? placed.start : from;
    final ends = until != null && until < placed.end ? until : placed.end;
    if (ends <= starts) return null;
    return ClipMix._(
      placed: placed,
      delay: starts - from,
      seek: placed.from + (starts - placed.start),
      plays: ends - starts,
      fade: _fadeOf(placed.fadeAt, starts),
      cutBefore: starts - placed.start,
      cutAfter: placed.end - ends,
    );
  }

  /// The fade of a clip that starts to fade out at [fadeAt] and starts in
  /// the mix at [starts], or null when it does not fade.
  static ClipFade? _fadeOf(Duration? fadeAt, Duration starts) {
    if (fadeAt == null) return null;
    if (fadeAt >= starts) {
      return ClipFade(
        after: fadeAt - starts,
        from: 1,
        length: ClipTrack.handover,
      );
    }
    final into = starts - fadeAt;
    final left = ClipTrack.handover - into;
    return ClipFade(
      after: Duration.zero,
      from: left.inMicroseconds / ClipTrack.handover.inMicroseconds,
      length: left,
    );
  }
}
