import "package:meta/meta.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/studio_setting.dart";

/// The track a [StudioClip] plays on, and every rule that differs by
/// track, in one place: which keys it may play with, whether it is one
/// per key and holds its stage, whether its sound is trimmed to where it
/// sounds, and whether a film mixes it.
enum ClipTrack {
  /// The voice: one clip per stage, keyed by the stage, which holds its
  /// stage until it ends ([StudioLayer]) and plays its sound whole.
  voice(
    kinds: {StudioKind.stage},
    onePerKey: true,
    holdsStage: true,
    trimmed: false,
    filmed: true,
  ),

  /// A sound effect, tied to a stage or a beat; sounds may overlap, and
  /// each plays only where its sound is not silent ([StudioSound.start]).
  sound(
    kinds: {StudioKind.stage, StudioKind.beat},
    onePerKey: false,
    holdsStage: false,
    trimmed: true,
    filmed: true,
  ),

  /// A piece of music, tied to a stage or a beat; several may play. A
  /// film leaves music out until Presentor mixes it.
  music(
    kinds: {StudioKind.stage, StudioKind.beat},
    onePerKey: false,
    holdsStage: false,
    trimmed: false,
    filmed: false,
  );

  const ClipTrack({
    required this.kinds,
    required this.onePerKey,
    required this.holdsStage,
    required this.trimmed,
    required this.filmed,
  });

  /// The track a clip plays on when none is named.
  static const added = voice;

  /// The kinds of key a clip on this track may play with.
  final Set<StudioKind> kinds;

  /// Whether a key has at most one clip on this track: the clip's id is
  /// then its key ([StudioClip.id]), so a second one replaces the first
  /// and two branches that each add one conflict.
  final bool onePerKey;

  /// Whether a clip on this track holds its stage until it ends, when the
  /// stage has no hold of its own ([StudioLayer]).
  final bool holdsStage;

  /// Whether a clip on this track plays its sound only where it sounds
  /// ([StudioSound.start] to [StudioSound.end]) rather than whole, unless
  /// the clip cuts it itself.
  final bool trimmed;

  /// Whether a film mixes the clips on this track.
  final bool filmed;

  /// The track called [name], or null for a name no track has.
  static ClipTrack? named(String name) =>
      values.where((track) => track.name == name).firstOrNull;

  /// The track called [name].
  ///
  /// Throws a [FormatException] naming the tracks otherwise.
  static ClipTrack parse(String name) =>
      named(name) ??
      (throw FormatException(
        '"$name" is no track; the tracks are '
        "${values.map((track) => track.name).join(", ")}",
      ));

  /// Whether a play reaches [key] for a clip on this track: [reached] says
  /// whether a play reaches a key of a kind, and only the [kinds] of this
  /// track count.
  bool reaches(
    String key,
    bool Function(StudioKind kind, String key) reached,
  ) => kinds.any((kind) => reached(kind, key));

  /// What a clip on this track plays with, as people read it, such as
  /// `stage or beat`.
  String get keysWord => [for (final kind in kinds) kind.name].join(" or ");
}

/// An audio file of a talk and what was measured of it: its [length], and
/// where it [start]s and [end]s sounding (where it is not silent). A row
/// of the studio file's sounds table, by its [file].
///
/// Clips place a sound ([StudioClip]); one sound can play in many clips,
/// so a sound measured again moves every clip of it.
@immutable
class StudioSound {
  /// Creates the sound of the audio [file], relative to the talk's folder,
  /// which is [length] long and sounds from [start] to [end] (its end
  /// without one).
  ///
  /// Throws a [FormatException] when [file] is empty, [length] is not more
  /// than nothing, or it sounds outside its length or not at all.
  StudioSound({
    required this.file,
    required this.length,
    this.start = Duration.zero,
    Duration? end,
  }) : end = end ?? length {
    if (file.isEmpty) throw const FormatException("A sound needs a file");
    if (length <= Duration.zero) {
      throw FormatException("The sound $file is empty: it lasts $length");
    }
    if (start.isNegative || this.end > length || start >= this.end) {
      throw FormatException(
        "The sound $file sounds from ${start.inMilliseconds}ms to "
        "${this.end.inMilliseconds}ms, outside its "
        "${length.inMilliseconds}ms",
      );
    }
  }

  /// The path of the audio, relative to the talk's folder, such as
  /// `audio/liftoff.wav`; the sound's id.
  final String file;

  /// How long the audio is, as measured.
  final Duration length;

  /// Where the audio starts sounding: its silence at the start ends.
  final Duration start;

  /// Where the audio stops sounding: its silence at the end starts, or its
  /// [length].
  final Duration end;

  /// The name of the [file] without its folder and extension, such as
  /// `liftoff`.
  String get name {
    final base = file.split("/").last;
    final dot = base.lastIndexOf(".");
    return dot > 0 ? base.substring(0, dot) : base;
  }

  @override
  bool operator ==(Object other) =>
      other is StudioSound &&
      other.file == file &&
      other.length == length &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(file, length, start, end);

  @override
  String toString() =>
      "StudioSound($file, ${length.inMilliseconds}ms, sounds "
      "${start.inMilliseconds}ms to ${end.inMilliseconds}ms)";
}

/// A [sound] that plays when the deck reaches a key: a stage or a beat,
/// every round of a loop for a key without its rounds ([ScriptKey.covers]).
///
/// The clip starts [offset] after its key starts, which may be before it,
/// at [gain], and plays its sound from [from] to [to]: where it cuts the
/// sound ([cutIn], [cutOut]), or else where its [track] plays a sound
/// ([ClipTrack.trimmed]). A row of the studio file's clips table, by its
/// [id].
@immutable
class StudioClip {
  /// Creates the clip [id] on [track] of [sound], tied to [key].
  ///
  /// A clip on a track with one clip per key ([ClipTrack.onePerKey]), the
  /// voice, has its [key] as its id, and [id] is left out. Any other needs
  /// an [id] of one word without `/`, so it is never the id of a voice.
  ///
  /// Throws a [FormatException] when [key] is no key of a stage or a beat
  /// ([ScriptKey.isKey], not a mark), the id is wrong, [gain] is no finite
  /// number, [cutOut] lies past the end of the sound, or the clip keeps
  /// nothing of its sound.
  StudioClip({
    required this.track,
    required this.key,
    required this.sound,
    String? id,
    this.offset = Duration.zero,
    this.gain = 0,
    this.cutIn,
    this.cutOut,
  }) : id = track.onePerKey ? key : id ?? "" {
    if (!ScriptKey.isKey(key) || ScriptKey.isMark(key)) {
      throw FormatException(
        '"$key" is no key of a stage or a beat, such as Launch/liftoff or '
        "Launch/liftoff/climb, so no clip can be tied to it",
      );
    }
    if (track.onePerKey && id != null && id != key) {
      throw FormatException(
        "A ${track.name} clip is the one of its key, so its id is its key "
        "$key, not $id",
      );
    }
    if (!track.onePerKey && (this.id.isEmpty || _badId.hasMatch(this.id))) {
      throw FormatException(
        '"${this.id}" is no clip id: give it one word without "/"',
      );
    }
    if (!gain.isFinite) {
      throw FormatException("The clip ${this.id} has no gain: $gain");
    }
    if (cutOut case final out? when out > sound.length) {
      throw FormatException(
        "The clip ${this.id} cuts its sound at ${out.inMilliseconds}ms, past "
        "its end at ${sound.length.inMilliseconds}ms",
      );
    }
    if (from.isNegative || from >= to) {
      throw FormatException(
        "The clip ${this.id} keeps nothing of its sound: it plays from "
        "${from.inMilliseconds}ms to ${to.inMilliseconds}ms",
      );
    }
  }

  static final _badId = RegExp(r"[\s/]");

  /// The id of the clip in its talk, such as `tick`, or for a voice its
  /// stage's key.
  final String id;

  /// The track it plays on.
  final ClipTrack track;

  /// The key of the stage or beat it plays with, such as `Launch/liftoff`.
  final String key;

  /// The sound it plays.
  final StudioSound sound;

  /// When it starts from the start of its key; negative to start before
  /// it, such as to land an impact on its frame.
  final Duration offset;

  /// Its gain in decibels, 0 to play it as recorded.
  final double gain;

  /// Where in its sound it starts, in place of where its track starts a
  /// sound; null to leave that to the track.
  final Duration? cutIn;

  /// Where in its sound it stops, in place of where its track stops a
  /// sound; null to leave that to the track.
  final Duration? cutOut;

  /// Where in its sound it starts playing: [cutIn], or where its sound
  /// starts sounding on a trimmed track, or its start.
  Duration get from => cutIn ?? (track.trimmed ? sound.start : Duration.zero);

  /// Where in its sound it stops playing: [cutOut], or where its sound
  /// stops sounding on a trimmed track, or its end.
  Duration get to => cutOut ?? (track.trimmed ? sound.end : sound.length);

  /// How long it plays: from [from] to [to].
  Duration get played => to - from;

  /// When it ends from the start of its key.
  Duration get end => offset + played;

  /// This clip with the values given in place of its own. A clip that
  /// leaves a track with one clip per key gets [id], or else the name of
  /// its sound ([StudioSound.name]).
  StudioClip copyWith({
    String? id,
    ClipTrack? track,
    String? key,
    StudioSound? sound,
    Duration? offset,
    double? gain,
    Duration? Function()? cutIn,
    Duration? Function()? cutOut,
  }) {
    final next = track ?? this.track;
    final played = sound ?? this.sound;
    return StudioClip(
      id: next.onePerKey
          ? null
          : id ?? (this.track.onePerKey ? played.name : this.id),
      track: next,
      key: key ?? this.key,
      sound: played,
      offset: offset ?? this.offset,
      gain: gain ?? this.gain,
      cutIn: cutIn == null ? this.cutIn : cutIn(),
      cutOut: cutOut == null ? this.cutOut : cutOut(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StudioClip &&
      other.id == id &&
      other.track == track &&
      other.key == key &&
      other.sound == sound &&
      other.offset == offset &&
      other.gain == gain &&
      other.cutIn == cutIn &&
      other.cutOut == cutOut;

  @override
  int get hashCode =>
      Object.hash(id, track, key, sound, offset, gain, cutIn, cutOut);

  @override
  String toString() =>
      "StudioClip($id ${track.name} ${sound.file} on $key, offset "
      "${offset.inMilliseconds}ms, ${from.inMilliseconds}ms to "
      "${to.inMilliseconds}ms, ${gain}dB)";
}

/// Where a value a deck plays with comes from: its code, a setting of the
/// studio, or the voice clip that holds its stage.
enum StudioSource {
  /// The code, with the deck's own overrides.
  code,

  /// A setting of the studio file.
  studio,

  /// The voice clip of its stage, which holds the stage until it ends.
  voice,
}

/// What a talk's studio file gives a deck: its [settings], its [clips], the
/// holds the clips give ([voiceHolds]), and the [overrides] a deck plays
/// with, both together. Each value says where it comes from ([sourceOf]).
@immutable
class StudioLayer {
  /// The layer of [settings] and [clips]: a stage with a clip on a track
  /// that holds its stage ([ClipTrack.holdsStage]) and no hold set here
  /// holds until its clip ends ([StudioClip.end]), and never less than
  /// nothing. A hold set for the stage wins over its clip.
  StudioLayer(this.settings, this.clips) : voiceHolds = _holds(settings, clips);

  /// The layer of a talk without a studio file.
  static final none = StudioLayer(Overrides.none, const []);

  /// The settings of the studio file.
  final Overrides settings;

  /// The clips of the studio file.
  final List<StudioClip> clips;

  /// The holds the clips give the stages without a hold of their own.
  final Overrides voiceHolds;

  /// What a deck plays with over its own overrides: [settings] and
  /// [voiceHolds].
  late final Overrides overrides = settings.merge(voiceHolds);

  /// Where the value of [setting] for [key] comes from.
  StudioSource sourceOf(StudioSetting setting, String key) {
    if (settings.valueOf<Object>(setting, key) != null) {
      return StudioSource.studio;
    }
    if (voiceHolds.valueOf<Object>(setting, key) != null) {
      return StudioSource.voice;
    }
    return StudioSource.code;
  }

  static Overrides _holds(Overrides settings, List<StudioClip> clips) =>
      Overrides({
        for (final clip in clips)
          if (clip.track.holdsStage &&
              settings.valueOf<Duration>(StudioSetting.hold, clip.key) == null)
            StudioSetting.hold.on(clip.key): clip.end.isNegative
                ? Duration.zero
                : clip.end,
      });

  @override
  bool operator ==(Object other) =>
      other is StudioLayer &&
      other.settings == settings &&
      _sameClips(other.clips, clips);

  @override
  int get hashCode => Object.hash(settings, Object.hashAll(clips));

  static bool _sameClips(List<StudioClip> a, List<StudioClip> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}

/// The moment a stage or a beat started in a play: its [key], with its
/// rounds, which of the two it is ([kind]), and when, [at], on the clock of
/// the play.
typedef StudioCue = ({String key, StudioKind kind, Duration at});

/// A [clip] placed in a play: it plays for the cue of [key], which started
/// [at], from [start], its offset after that.
@immutable
class PlacedClip {
  /// Places [clip] for the cue of [key] at [at].
  PlacedClip(this.clip, this.key, this.at) : start = at + clip.offset;

  /// The clip that plays.
  final StudioClip clip;

  /// The key of the stage or beat it plays with, with its rounds, such as
  /// `Launch/fall/bounce#2/drop`.
  final String key;

  /// When [key] started.
  final Duration at;

  /// When the clip starts: [at] moved by its offset.
  final Duration start;

  /// The round of the innermost loop in [key] ([ScriptKey.roundOf]).
  int? get round => ScriptKey.roundOf(key);

  /// When the clip ends.
  Duration get end => start + clip.played;

  /// The placed clip as JSON, with its times in milliseconds.
  Map<String, Object?> toJson() => {
    "clip": clip.id,
    "track": clip.track.name,
    "sound": clip.sound.file,
    "key": key,
    "round": ?round,
    "atMs": at.inMilliseconds,
    "startMs": start.inMilliseconds,
    "fromMs": clip.from.inMilliseconds,
    "playsMs": clip.played.inMilliseconds,
    "offsetMs": clip.offset.inMilliseconds,
    "gainDb": clip.gain,
  };

  @override
  bool operator ==(Object other) =>
      other is PlacedClip &&
      other.clip == clip &&
      other.key == key &&
      other.at == at;

  @override
  int get hashCode => Object.hash(clip, key, at);

  @override
  String toString() =>
      "PlacedClip(${clip.id} on $key at ${at.inMilliseconds}ms, starts "
      "${start.inMilliseconds}ms)";
}

/// Where [clips] play for [cues], the stages and beats a play started and
/// when, in the order they start: a clip plays for every cue its key
/// covers ([ScriptKey.covers]), so a key without its rounds plays every
/// round of its loop, and only with a cue of a kind its track plays with
/// ([ClipTrack.kinds]), so a voice plays only with its stage. The one
/// placement of clips, for the timeline, a film, and the launcher.
List<PlacedClip> placeClips(
  Iterable<StudioCue> cues,
  Iterable<StudioClip> clips,
) {
  final placed = [
    for (final (:key, :kind, :at) in cues)
      for (final clip in clips)
        if (clip.track.kinds.contains(kind) && ScriptKey.covers(clip.key, key))
          PlacedClip(clip, key, at),
  ];
  return placed..sort((a, b) => a.start.compareTo(b.start));
}
