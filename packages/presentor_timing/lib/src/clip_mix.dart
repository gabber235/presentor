import "dart:math";

import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/studio_clip.dart";

/// How one placed clip sounds in a mix that starts at a moment of the
/// talk's clock: when it starts after the mix starts, where in its sound,
/// for how long, how loud, and how it fades. The one plan both the
/// launcher's studio playback and a film's ffmpeg mix follow
/// ([ClipMixing.mixFrom]).
@immutable
class ClipMix {
  const ClipMix._({
    required this.placed,
    required this.delay,
    required this.seek,
    required this.plays,
    required this.fades,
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

  /// How it fades, in order, from when it starts in the mix
  /// ([PlacedClip.fades]). A mix that starts inside a fade goes on from as
  /// loud as the clip is there, over what is left of that fade.
  final List<ClipFade> fades;

  /// The share of its volume it starts at in the mix: less than 1 inside a
  /// fade.
  double get startsAt => placed.levelAt(seek - placed.from);

  /// How much of it lies before the mix starts and is not heard.
  final Duration cutBefore;

  /// How much of it lies after the mix ends and is not heard.
  final Duration cutAfter;

  /// Resumes [late] into the audible part of this clip, preserving its
  /// original end and any fade already in progress.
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

  /// Its gain, in decibels: its clip's and its automatic level
  /// ([PlacedClip.gain]).
  double get gain => placed.gain;

  /// Its gain as a linear volume, 1 at 0 dB.
  double get volume => pow(10, gain / 20).toDouble();

  /// [delay] in samples at [rate] samples a second, to the nearest one.
  int delayIn(int rate) => (delay.inMicroseconds * rate / 1000000).round();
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
      fades: [
        for (final fade in placed.fades)
          if (fade.resumedAt(starts - placed.start) case final left?
              when left.after < ends - starts)
            left,
      ],
      cutBefore: starts - placed.start,
      cutAfter: placed.end - ends,
    );
  }
}
