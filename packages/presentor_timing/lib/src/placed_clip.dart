import "dart:math";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/sound_balance.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_sound.dart";

/// The moment a stage, a beat or a mark started in a play: its [key], with
/// its rounds, which of the three it is ([kind]), and when, [at], on the
/// clock of the play. A beat's end is a mark of its own ([ScriptKey.end]).
typedef StudioCue = ({String key, StudioKind kind, Duration at});

/// The folders a placed clip's audio lives in: the talk's own folder, the
/// folder's sound library, whose audio every pick plays, and the talk's
/// cache of pitch shifts and decoded copies. The one way the studio, the film
/// and the launcher find a clip's audio ([pathOf], [decodedOf]).
@immutable
class AudioFolders {
  /// The audio of the talk in [talk] and of the library in [library].
  const AudioFolders({required this.talk, required this.library});

  /// The talk's folder.
  final String talk;

  /// The sound library's folder, such as `sounds` at the root of the talks
  /// folder.
  final String library;

  /// The folder of the talk's pitch shifts and stretches, below its folder:
  /// each a rendering of a sound shifted by some cents and stretched by some
  /// factor, made once, kept out of git with the rest of `build`.
  static const pitched = "build/pitched";

  /// The path of the audio [placed] is made from: its sound's file in the
  /// library for a pick, in the talk for every other clip.
  String sourceOf(PlacedClip placed) =>
      "${placed.clip.sound is TalkSound ? talk : library}/"
      "${placed.sound.file}";

  /// The path of the audio [placed] plays: its [sourceOf], or for a clip
  /// shifted by some cents or stretched the rendering of that in [pitched],
  /// by the sound's hash, the cents and the stretch, which plays at its own
  /// speed.
  String pathOf(PlacedClip placed) => placed.rendered
      ? "$talk/$pitched/${placed.sound.hash}_${placed.cents}"
            "${placed.stretch == 1 ? "" : "_${(placed.stretch * 1000).round()}"}"
            ".wav"
      : sourceOf(placed);

  static const _played = {"wav", "mp3", "flac", "ogg"};

  /// The path of the copy of [sound] that the player reads, made once like
  /// those in [pitched], or `null` for a format it reads as it is.
  String? decodedOf(StudioSound sound) => _played.contains(sound.format)
      ? null
      : "$talk/build/studio_preview/${sound.hash}.wav";
}

/// A straight change of a clip's volume, the one way the studio's playback,
/// a film's mix and the timeline read a fade: [after] it starts, from [from]
/// of its volume [to] another share of it, over [length].
@immutable
class ClipFade {
  /// A fade [after] the clip starts, from [from] of its volume [to] another
  /// share of it, over [length].
  const ClipFade({
    required this.after,
    required this.from,
    required this.to,
    required this.length,
  });

  /// When it starts, after the clip starts.
  final Duration after;

  /// The share of the clip's volume it starts at.
  final double from;

  /// The share of the clip's volume it ends at.
  final double to;

  /// How long it takes.
  final Duration length;

  /// When it is done, after the clip starts.
  Duration get end => after + length;

  /// The share of the clip's volume [at] after the clip starts, for a moment
  /// within the fade.
  double levelAt(Duration at) =>
      from +
      (to - from) * ((at - after).inMicroseconds / length.inMicroseconds);

  /// What is left of it for a clip that starts [into] its sound: this fade
  /// from as loud as the clip is there, or null once it is done.
  ClipFade? resumedAt(Duration into) {
    if (end <= into) return null;
    if (after >= into) {
      return ClipFade(after: after - into, from: from, to: to, length: length);
    }
    return ClipFade(
      after: Duration.zero,
      from: levelAt(into),
      to: to,
      length: end - into,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ClipFade &&
      other.after == after &&
      other.from == from &&
      other.to == to &&
      other.length == length;

  @override
  int get hashCode => Object.hash(after, from, to, length);

  @override
  String toString() =>
      "ClipFade(after: $after, from: $from, to: $to, length: $length)";
}

/// A [clip] placed in a play, playing [sound]: it plays for the cue of
/// [key], which started [at], from [start] until it ends, or until a later
/// clip of its track takes over ([until]). It [lands] its offset after [at]:
/// a pick whose kind lands on its hit starts its [lead] before that, so
/// what is heard falls on what is seen, and every other clip starts then.
@immutable
class PlacedClip {
  /// Places [clip], playing [sound], for the cue of [key] at [at], playing
  /// on until [until] when a later clip of its track takes over then or it
  /// is to stop there. It plays [level] decibels over its own gain, and a
  /// pick of [kind] [cents] off its pitch. The beat it plays with ends at
  /// [beatEnd], and the play at [playEnd].
  PlacedClip(
    this.clip,
    this.sound,
    this.key,
    this.at, {
    this.until,
    this.kind,
    this.level = 0,
    this.cents = 0,
    this.beatEnd,
    this.playEnd,
    Duration? rootAt,
  }) : rootAt = rootAt ?? at,
       stretch = _stretchOf(clip, sound, kind, at, beatEnd, cents);

  /// The original presentation cue, used when exporting a selection.
  final Duration rootAt;

  /// The clip that plays.
  final StudioClip clip;

  /// The sound it plays: its clip's talk sound, or for a pick the library's
  /// sound it is pinned to or that the library picked for its cue.
  final StudioSound sound;

  /// The sound kind it is a pick of, or null for a clip of the studio file
  /// that plays as it is.
  final SoundKind? kind;

  /// What it plays over its clip's gain, in decibels, worked out from its
  /// sound, the talk's voice and what plays with it ([SoundBalance]).
  final double level;

  /// How far off its own pitch it plays, in cents, a hundredth of a
  /// semitone: a pick of a kind played again shortly after shifts a
  /// little, so the two do not sound like one sound twice.
  final int cents;

  /// How loud it plays, in decibels: its clip's gain and its [level].
  double get gain => clip.gain + level;

  /// When the beat it plays with ends, or null for a clip that plays with
  /// none, or with the end of one.
  final Duration? beatEnd;

  /// When the play ends, which is how far a loop plays, or null where that
  /// is not known: a loop then plays once.
  final Duration? playEnd;

  /// How much faster than recorded it plays at its own pitch, in steps of a
  /// thousandth: 1 unless its clip is stretched ([ClipFit.stretch]), and
  /// 0.5 for a sound that lasts twice as long.
  final double stretch;

  /// The slowest and the fastest a sound is stretched; beyond that it no
  /// longer sounds like itself.
  static const stretches = (slowest: 0.25, fastest: 4.0);

  static double _stretchOf(
    StudioClip clip,
    StudioSound sound,
    SoundKind? kind,
    Duration at,
    Duration? beatEnd,
    int cents,
  ) {
    if (clip.fit != ClipFit.stretch) return 1;
    final window = clip.toIn(sound) - clip.fromIn(sound);
    final lead = kind == null
        ? Duration.zero
        : clip.leadIn(sound, kind.landing);
    final (heard, room) = switch (clip.length) {
      final length? => (window, length),
      null => (window - lead, (beatEnd ?? at) - at - clip.offset),
    };
    if (room <= Duration.zero || heard <= Duration.zero) return 1;
    final factor =
        heard.inMicroseconds / room.inMicroseconds / _pitchSpeed(cents);
    return (factor.clamp(stretches.slowest, stretches.fastest) * 1000).round() /
        1000;
  }

  /// How it fits its beat: as its clip says ([StudioClip.fit]), or by itself
  /// cut with its beat when it is a pick of a kind that ends with it
  /// ([SoundEnding.beat]) and no cut of its own says where it stops.
  ClipFit get fit {
    if (clip.fit case final fit?) return fit;
    final ends = kind?.ending == SoundEnding.beat && clip.cutOut == null;
    return ends ? ClipFit.cut : ClipFit.whole;
  }

  /// How much faster than recorded the file it plays
  /// ([AudioFolders.pathOf]) runs: by its [cents], such as 1.0174 for 30
  /// cents up, and by its [stretch].
  double get speed => _pitchSpeed(cents) * stretch;

  /// Whether it plays a rendering of its sound rather than the sound: one
  /// shifted by its [cents] or stretched.
  bool get rendered => cents != 0 || stretch != 1;

  static double _pitchSpeed(int cents) => pow(2, cents / 1200).toDouble();

  /// Where in the file it plays it starts: its clip's cut in, on the clock
  /// of that file.
  Duration get from => _shifted(clip.fromIn(sound));

  /// How long what its clip keeps of its sound lasts, on the clock of the
  /// file it plays: what it would play with no beat to end with, and one
  /// round of a loop.
  Duration get kept => _shifted(clip.toIn(sound) - clip.fromIn(sound));

  /// How long it plays when no later clip takes over: all it [kept], less
  /// what a cut at the end of its beat takes ([ClipFit.cut]), and for a loop
  /// every round until the play ends.
  late final Duration played = _played();

  Duration _played() {
    if (loops) return playEnd! - start;
    return isCut ? beatEnd! - start : kept;
  }

  /// Whether it plays more than one round of its sound.
  bool get loops =>
      clip.loop &&
      kept > Duration.zero &&
      playEnd != null &&
      playEnd! - start > kept;

  /// Whether its beat ends before it would, and cuts it off.
  bool get isCut {
    final end = beatEnd;
    return fit == ClipFit.cut &&
        end != null &&
        end > start &&
        end - start < kept;
  }

  /// How long a sound fades that its beat cuts off, unless its clip fades it
  /// itself: enough to hear no edge.
  static const cutFade = Duration(milliseconds: 90);

  Duration _shifted(Duration time) =>
      rendered ? (time.inMicroseconds / speed).microseconds : time;

  /// The key of the stage, beat or mark it plays with, with its rounds,
  /// such as `Launch/fall/bounce#2/drop`.
  final String key;

  /// When [key] started.
  final Duration at;

  /// When the clip starts: its [lead] before it [lands].
  late final Duration start = lands - lead;

  /// The moment it is for: [at] moved by its clip's offset.
  Duration get lands => at + clip.offset;

  /// How long before it [lands] it starts, on the clock of its shift: what
  /// a pick needs to hit on its moment ([StudioClip.leadIn]), and nothing
  /// for a clip that is no pick.
  Duration get lead => switch (kind) {
    final kind? => _shifted(clip.leadIn(sound, kind.landing)),
    null => Duration.zero,
  };

  /// When a later clip of its track starts and takes over, or its
  /// [StudioClip.until] stops it, for a clip that plays on
  /// ([ClipTrack.playsOn]), or null.
  final Duration? until;

  /// The round of the innermost loop in [key] ([ScriptKey.roundOf]).
  int? get round => ScriptKey.roundOf(key);

  /// When it starts to fade out, over its [StudioClip.handover], since a
  /// later clip took over or it was stopped before it ended; null when it
  /// plays to its end.
  Duration? get fadeAt => switch (until) {
    final until? when until < start + played => until,
    _ => null,
  };

  /// When the clip ends: at the end of what it plays, or once it faded
  /// out after a later clip took over. One that is taken over as it starts
  /// ends there, unheard.
  Duration get end {
    final whole = start + played;
    final faded = fadeAt;
    if (faded == null) return whole;
    if (faded <= start) return start;
    final out = faded + clip.handover;
    return out < whole ? out : whole;
  }

  /// How long it fades in: its clip's fade ([StudioClip.fadeIn]), never
  /// longer than it plays.
  Duration get fadeIn => clip.fadeIn < played ? clip.fadeIn : played;

  /// How long it fades out before its own end: its clip's fade
  /// ([StudioClip.fadeOut]), or [cutFade] where its beat cuts it off and its
  /// clip has none; never into its fade in.
  Duration get fadeOut {
    final room = played - fadeIn;
    final fade = isCut && clip.fadeOut == Duration.zero
        ? cutFade
        : clip.fadeOut;
    return fade < room ? fade : room;
  }

  /// Every fade it plays, in order and never over each other: its fade in,
  /// then its fade out, or its [StudioClip.handover] to a later clip. A
  /// handover that starts during a fade goes on from as loud as the clip is
  /// there, and reaches silence no later than its own fade out would.
  late final List<ClipFade> fades = _fades();

  List<ClipFade> _fades() {
    final own = [
      if (fadeIn > Duration.zero)
        ClipFade(after: Duration.zero, from: 0, to: 1, length: fadeIn),
      if (fadeOut > Duration.zero)
        ClipFade(after: played - fadeOut, from: 1, to: 0, length: fadeOut),
    ];
    final over = fadeAt;
    if (over == null) return List.unmodifiable(own);
    final at = over - start;
    final out = at + clip.handover;
    if (out == at) return List.unmodifiable(own.where((f) => f.end <= at));
    final silent = fadeOut > Duration.zero && played < out ? played : out;
    final level = _levelOf(own, at);
    return List.unmodifiable([
      for (final fade in own)
        if (fade.end <= at)
          fade
        else if (fade.after < at)
          ClipFade(
            after: fade.after,
            from: fade.from,
            to: level,
            length: at - fade.after,
          ),
      ClipFade(after: at, from: level, to: 0, length: silent - at),
    ]);
  }

  /// The share of its own volume it plays at [into] after its start, by its
  /// [fades].
  double levelAt(Duration into) => _levelOf(fades, into);

  static double _levelOf(List<ClipFade> fades, Duration into) {
    var level = fades.firstOrNull?.from ?? 1;
    for (final fade in fades) {
      if (into < fade.after) return level;
      if (into < fade.end) return fade.levelAt(into);
      level = fade.to;
    }
    return level;
  }

  /// This placement moved by [by] on the clock of the play, such as onto
  /// a film's clock that starts later.
  PlacedClip movedBy(Duration by) => PlacedClip(
    clip,
    sound,
    key,
    at + by,
    rootAt: rootAt + by,
    until: until == null ? null : until! + by,
    kind: kind,
    level: level,
    cents: cents,
    beatEnd: beatEnd == null ? null : beatEnd! + by,
    playEnd: playEnd == null ? null : playEnd! + by,
  );

  /// This placement, ended at [until] by a later clip of its track or by its
  /// own [StudioClip.until].
  PlacedClip handedOver(Duration until) => _with(clip, until, level);

  /// This placement started over at [start], playing from the start of its
  /// sound until what ended it before does.
  PlacedClip startedOverAt(Duration start) {
    final by = start - this.start;
    return PlacedClip(
      clip,
      sound,
      key,
      at + by,
      rootAt: rootAt,
      until: until,
      kind: kind,
      level: level,
      cents: cents,
      beatEnd: beatEnd == null ? null : beatEnd! + by,
      playEnd: playEnd,
    );
  }

  /// This placement playing [level] decibels over its clip's gain.
  PlacedClip atLevel(double level) => _with(clip, until, level);

  /// This placement of [clip], another version of its clip.
  PlacedClip withClip(StudioClip clip) => _with(clip, until, level);

  PlacedClip _with(StudioClip clip, Duration? until, double level) =>
      PlacedClip(
        clip,
        sound,
        key,
        at,
        rootAt: rootAt,
        until: until,
        kind: kind,
        level: level,
        cents: cents,
        beatEnd: beatEnd,
        playEnd: playEnd,
      );

  /// The placed clip as JSON, with its times in milliseconds.
  Map<String, Object?> toJson() => {
    "clip": clip.id,
    "track": clip.track.name,
    "sound": sound.hash,
    "name": sound.name,
    "kind": ?kind?.name,
    if (kind != null) "pinned": clip.sound is PinnedSound,
    "key": key,
    "round": ?round,
    "parent": ?clip.parentId,
    "atMs": at.inMilliseconds,
    "startMs": start.inMilliseconds,
    if (kind != null) "landsMs": lands.inMilliseconds,
    "fromMs": from.inMilliseconds,
    "playsMs": (end - start).inMilliseconds,
    "fadeAtMs": ?fadeAt?.inMilliseconds,
    if (fadeIn > Duration.zero) "fadeInMs": fadeIn.inMilliseconds,
    if (fadeOut > Duration.zero) "fadeOutMs": fadeOut.inMilliseconds,
    "offsetMs": clip.offset.inMilliseconds,
    "gainDb": clip.gain,
    if (kind != null || level != 0) "levelDb": level,
    if (kind != null) "cents": cents,
    if (fit != ClipFit.whole) "fit": fit.name,
    if (stretch != 1) "stretch": stretch,
    if (loops) "loops": true,
  };

  @override
  bool operator ==(Object other) =>
      other is PlacedClip &&
      other.clip == clip &&
      other.rootAt == rootAt &&
      other.sound == sound &&
      other.key == key &&
      other.at == at &&
      other.start == start &&
      other.until == until &&
      other.kind == kind &&
      other.level == level &&
      other.cents == cents &&
      other.beatEnd == beatEnd &&
      other.playEnd == playEnd;

  @override
  int get hashCode => Object.hash(
    clip,
    sound,
    key,
    at,
    rootAt,
    until,
    kind,
    level,
    cents,
    beatEnd,
    playEnd,
  );

  @override
  String toString() =>
      "PlacedClip(${clip.id} ${sound.name} on $key at ${at.inMilliseconds}ms, "
      "starts ${start.inMilliseconds}ms, ends ${end.inMilliseconds}ms)";
}
