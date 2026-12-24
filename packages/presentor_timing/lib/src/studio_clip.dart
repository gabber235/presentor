import "dart:math";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";
import "package:presentor_timing/src/overrides.dart";
import "package:presentor_timing/src/script_key.dart";
import "package:presentor_timing/src/sound_balance.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_setting.dart";
import "package:presentor_timing/src/studio_table.dart";

/// The track a [StudioClip] plays on, and every rule that differs by
/// track, in one place: which keys it may play with, whether it is one
/// per key and holds its stage, whether its sound is trimmed to where it
/// sounds, and whether it plays on across stages. A [pick] plays a sound
/// of the folder's library; every other track plays a sound of its talk.
enum ClipTrack {
  /// The voice: one clip per stage, keyed by the stage, which holds its
  /// stage until it ends ([StudioLayer]) and plays its sound whole.
  voice(
    kinds: {StudioKind.stage},
    onePerKey: true,
    holdsStage: true,
    trimmed: false,
    playsOn: false,
  ),

  /// A voice recording placed freely across stage boundaries. Unlike a
  /// stage take it never changes the length of a stage.
  narration(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
    onePerKey: false,
    holdsStage: false,
    trimmed: false,
    playsOn: false,
  ),

  /// A sound effect, tied to a stage, a beat or a mark (a beat's end
  /// too, [ScriptKey.end]); sounds may overlap, each plays for every cue
  /// its key covers, every round of a loop, and only where its sound is
  /// not silent ([StudioSound.start]).
  sound(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
    onePerKey: false,
    holdsStage: false,
    trimmed: true,
    playsOn: false,
  ),

  /// The pick of a sound kind a beat hits ([SoundKind]): one clip per
  /// key, keyed by the cue of its hit, the beat's, a mark's or its end's
  /// ([SoundHit.keyIn]). The beat's code declares it, its sound left to
  /// the library, which picks one of the kind's group per cue
  /// ([AutoSound]); a clip here is the presenter's change to it: a pin to
  /// one sound of the library ([PinnedSound]), a nudge, a gain, a cut or a
  /// mute.
  pick(
    kinds: {StudioKind.beat, StudioKind.mark},
    onePerKey: true,
    holdsStage: false,
    trimmed: true,
    playsOn: false,
  ),

  /// A piece of music, tied to a stage, a beat or a mark: it starts once,
  /// the first time its key starts, and plays on across stages until it
  /// ends, or fades out where it is told to stop ([StudioClip.until]) or
  /// the next piece takes over ([StudioClip.handover]).
  music(
    kinds: {StudioKind.stage, StudioKind.beat, StudioKind.mark},
    onePerKey: false,
    holdsStage: false,
    trimmed: false,
    playsOn: true,
  );

  const ClipTrack({
    required this.kinds,
    required this.onePerKey,
    required this.holdsStage,
    required this.trimmed,
    required this.playsOn,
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

  /// Whether a clip on this track starts once, at the first cue its key
  /// covers, never again for a later round, and plays on across stages
  /// until it ends or the next clip on its track starts, fading out over
  /// its [StudioClip.handover] then ([placeClips]).
  final bool playsOn;

  /// Whether a clip on this track plays at a level of its own
  /// ([SoundBalance]); the voice tracks play as recorded.
  bool get levelled => this != voice && this != narration;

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

  /// The sound a clip on this track plays when its sound column holds
  /// [hash], the one parser of that column: on the pick the library's,
  /// pinned by [hash] ([PinnedSound]) or left to the library where it is
  /// null ([AutoSound]); on any other track the sound of [talk], the
  /// talk's sounds, by [hash]. [clip] names the clip in a refusal.
  ///
  /// Throws a [FormatException] when a clip off the pick names no sound
  /// of [talk].
  ClipSound soundOf(
    String? hash,
    Map<String, StudioSound> talk, {
    String clip = "",
  }) {
    if (this == pick) {
      return hash == null ? const AutoSound() : PinnedSound(hash);
    }
    final named = clip.isEmpty ? "A $name clip" : "The $name clip $clip";
    if (hash == null) {
      throw FormatException(
        "$named plays no sound; only a pick leaves its sound to the library",
      );
    }
    return TalkSound(
      talk[hash] ??
          (throw FormatException(
            "$named plays the sound $hash, which the talk does not hold",
          )),
    );
  }

  /// The sound [text] names for a clip on this track, as people write it:
  /// a sound of [talk], the talk's sounds, by its hash or name
  /// ([StudioSounds.named]).
  ///
  /// Throws a [FormatException] on the pick, whose sound only a pin sets
  /// ([StudioLayerPins.pinning]), and for a sound [talk] does not have.
  ClipSound soundNamed(String text, Map<String, StudioSound> talk) {
    if (this == pick) {
      throw const FormatException(
        "A pick's sound is set only by a pin: pin it with presentor studio "
        "pin <talk> <key> <sound>, or leave it to the library with "
        "presentor studio unpin <talk> <key>",
      );
    }
    return TalkSound(talk.named(text));
  }

  /// What a clip on this track plays with, as people read it, such as
  /// `stage or beat`.
  String get keysWord => [for (final kind in kinds) kind.name].join(" or ");
}

/// How long a clip lasts beside the beat it plays with ([StudioClip.fit]).
enum ClipFit {
  /// As long as what it plays of its sound, also past its beat.
  whole,

  /// Until its beat ends at the latest, cut off there with a short fade.
  cut,

  /// Exactly until its beat ends, or for a length of its own
  /// ([StudioClip.length]): played slower or faster at its own pitch.
  stretch;

  /// The fit called [name].
  ///
  /// Throws a [FormatException] naming the fits otherwise.
  static ClipFit parse(String name) =>
      values.where((fit) => fit.name == name).firstOrNull ??
      (throw FormatException(
        '"$name" is no fit; the fits are '
        "${values.map((fit) => fit.name).join(", ")}",
      ));
}

const _equality = MapEquality<Object, Object?>();

/// An audio file of a talk and what was measured of it: its [length], and
/// where it [start]s and [end]s sounding (where it is not silent). A row
/// of the studio file's sounds table ([SoundField]), by its [hash].
///
/// A sound is its audio: it is keyed by the sha256 of its bytes, which Git
/// LFS uses as its id too, and its file is named by it ([file]). So the
/// same audio is the same sound on every branch and in every talk, a merge
/// never conflicts on a sound, and another recording is another sound.
/// Clips place a sound ([StudioClip]); one sound can play in many clips.
@immutable
class StudioSound {
  /// Creates the sound of the audio whose sha256 is [hash], called [name],
  /// stored as a [format] file, which is [length] long and sounds from
  /// [start] to [end] (its end without one).
  ///
  /// Throws a [FormatException] when [hash] is no sha256, [length] is not
  /// more than nothing, or it sounds outside its length or not at all.
  StudioSound({
    required String hash,
    required String name,
    required String format,
    required Duration length,
    Duration start = Duration.zero,
    Duration? end,
    double? loudness,
    double? peak,
    Duration? hit,
    String? source,
    String? license,
    String? author,
  }) : this.of({
         SoundField.hash: hash,
         SoundField.name: name,
         SoundField.format: format,
         SoundField.length: length,
         SoundField.start: start,
         SoundField.end: end ?? length,
         SoundField.loudness: loudness,
         SoundField.peak: peak,
         SoundField.hit: hit,
         SoundField.source: source,
         SoundField.license: license,
         SoundField.author: author,
       });

  /// Creates the sound of [values], as a deck plays them; a value it lacks
  /// is its field's fallback.
  ///
  /// Throws a [FormatException] as the default constructor does.
  StudioSound.of(Map<SoundField, Object?> values)
    : values = Map.unmodifiable({
        for (final field in SoundField.values)
          field: values[field] ?? field.fallback,
      }) {
    if (!_sha256.hasMatch(hash)) {
      throw FormatException('"$hash" is no sha256 of a sound\'s audio');
    }
    if (name.isEmpty || !_format.hasMatch(format)) {
      throw FormatException(
        "The sound $hash needs a name and a format, not \"$name\" and "
        "\"$format\"",
      );
    }
    if (length <= Duration.zero) {
      throw FormatException("The sound $name is empty: it lasts $length");
    }
    if (loudness case final loudness? when !loudness.isFinite) {
      throw FormatException("The sound $name has no loudness: $loudness");
    }
    if (peak case final peak? when !peak.isFinite) {
      throw FormatException("The sound $name has no peak: $peak");
    }
    if ((loudness == null) != (peak == null)) {
      throw FormatException(
        "The sound $name needs its loudness and its peak, measured together",
      );
    }
    if (hit case final hit? when hit.isNegative || hit > length) {
      throw FormatException(
        "The sound $name hits at ${hit.inMilliseconds}ms, outside its "
        "${length.inMilliseconds}ms",
      );
    }
    if (start.isNegative || end > length || start >= end) {
      throw FormatException(
        "The sound $name sounds from ${start.inMilliseconds}ms to "
        "${end.inMilliseconds}ms, outside its ${length.inMilliseconds}ms",
      );
    }
  }

  /// The sound a row of the sounds table holds, by column.
  ///
  /// Throws a [FormatException] when the row is no sound.
  factory StudioSound.ofRow(Map<String, Object?> row) =>
      StudioSound.of(StudioTable.sounds.valuesOf(row));

  /// The folder of a talk that holds its audio, which Git LFS stores.
  static const folder = "audio";

  static final _sha256 = RegExp(r"^[0-9a-f]{64}$");
  static final _format = RegExp(r"^[a-z0-9]+$");

  /// Every value of the sound, by its field, as a deck plays it.
  final Map<SoundField, Object?> values;

  /// The sha256 of the audio, in lowercase hex: the sound's id.
  String get hash => values[SoundField.hash]! as String;

  /// What people call it, such as `liftoff`.
  String get name => values[SoundField.name]! as String;

  /// The extension of its file, such as `wav`.
  String get format => values[SoundField.format]! as String;

  /// How long the audio is, as measured.
  Duration get length => values[SoundField.length]! as Duration;

  /// Where the audio starts sounding: its silence at the start ends.
  Duration get start => values[SoundField.start]! as Duration;

  /// Where the audio stops sounding: its silence at the end starts, or its
  /// [length].
  Duration get end => values[SoundField.end]! as Duration;

  /// How loud it is where it sounds, in LUFS of short term loudness, as
  /// measured with its [peak] when it was added, or null for a sound never
  /// measured, such as one that never sounds.
  double? get loudness => values[SoundField.loudness] as double?;

  /// Its highest sample where it sounds, in dB of full scale, as measured
  /// with its [loudness], or null when that is null.
  double? get peak => values[SoundField.peak] as double?;

  /// Where in the audio it hits: the first moment about as loud as its
  /// loudest, which is when the ear says it happened, such as 360 ms into a
  /// whoosh that swells. Null for a sound never measured for it. A pick of
  /// a kind that lands on its hit ([SoundLanding.hit]) starts this much
  /// before the moment it is for ([PlacedClip.lead]).
  Duration? get hit => values[SoundField.hit] as Duration?;

  /// Where it is from, such as the page of its pack, or null.
  String? get source => values[SoundField.source] as String?;

  /// Its license, such as `CC0-1.0`, or null.
  String? get license => values[SoundField.license] as String?;

  /// Who made it, or null.
  String? get author => values[SoundField.author] as String?;

  /// The loudness every sound is evened to in a talk without a voice to
  /// play under ([SoundBalance]): -18 LUFS of short term loudness.
  static const evenedLoudness = -18.0;

  /// The most a sound is raised or lowered to even it, in decibels, so a
  /// nearly silent file never comes out as noise.
  static const evenedRange = 24.0;

  /// The highest anything plays, in dB of full scale: -1 dBFS. A pick's
  /// level never lifts its [peak] above it ([levelAt]), and the studio and
  /// the film limit their whole mix to it, so sounds that play together
  /// never clip either.
  static const peakCeiling = -1.0;

  /// The gain, in decibels, that brings it to [evenedLoudness], so every
  /// sound of a group sounds alike: its [levelAt] a normal importance.
  double get evenedGain => levelAt(SoundImportance.normal);

  /// The level, in decibels, it plays at for a kind of [importance]: the
  /// gain that brings it to the loudness [to] and the importance's level on
  /// top, but never so much that its [peak] goes over [peakCeiling], so a
  /// quiet sound with a loud peak, or an important one, stays a little under
  /// that. 0 for a sound never measured.
  double levelAt(SoundImportance importance, {double to = evenedLoudness}) {
    final (loudness, peak) = (this.loudness, this.peak);
    if (loudness == null || peak == null) return 0;
    final evened = (to - loudness).clamp(-evenedRange, evenedRange);
    return min(
      evened + importance.level,
      max(peakCeiling - peak, -evenedRange),
    );
  }

  /// This sound with where it is from, its license and its author.
  StudioSound withCredits({
    required String source,
    required String license,
    required String author,
  }) => StudioSound.of({
    ...values,
    SoundField.source: source,
    SoundField.license: license,
    SoundField.author: author,
  });

  /// The path of the audio, relative to the folder that holds it (a talk's
  /// folder, or the sound library's), named by its hash, such as
  /// `audio/9f86d08...0a08.wav`.
  String get file => "$folder/$hash.$format";

  /// The row of the sounds table that holds it, by column.
  Map<String, Object?> toRow() => StudioTable.sounds.rowOf(values);

  @override
  bool operator ==(Object other) =>
      other is StudioSound && _equality.equals(other.values, values);

  @override
  int get hashCode => _equality.hash(values);

  @override
  String toString() =>
      "StudioSound($name ${hash.substring(0, 12)}, "
      "${length.inMilliseconds}ms, sounds ${start.inMilliseconds}ms to "
      "${end.inMilliseconds}ms)";
}

/// Finding a sound of a talk's sounds, by hash.
extension StudioSounds on Map<String, StudioSound> {
  /// The sound [text] names: its hash, or the name only one sound has.
  ///
  /// Throws a [FormatException] naming the sounds otherwise.
  StudioSound named(String text) {
    if (this[text] case final sound?) return sound;
    final called = [
      for (final sound in values)
        if (sound.name == text) sound,
    ];
    if (called case [final only]) return only;
    throw FormatException(
      called.isEmpty
          ? 'The talk has no sound "$text"; its sounds are '
                "${isEmpty ? "none" : [for (final sound in values) "${sound.name} (${sound.hash})"].join(", ")}"
          : '${called.length} sounds are called "$text"; name one by its '
                "hash: ${called.map((sound) => sound.hash).join(", ")}",
    );
  }
}

/// The sound a [StudioClip] plays: a sound of its talk ([TalkSound]) on
/// every track but the pick, and on the pick a sound of the folder's
/// library, pinned by its hash ([PinnedSound]) or left to the library to
/// pick for each cue ([AutoSound]).
@immutable
sealed class ClipSound {
  const ClipSound();

  /// The hash of the sound it names, as the clip's sound column holds it,
  /// or null when the library picks one ([AutoSound]).
  String? get hash;
}

/// The sound of its talk a voice, sound or music clip plays.
final class TalkSound extends ClipSound {
  /// The talk's [sound].
  const TalkSound(this.sound);

  /// The sound, as the talk's sounds table holds it.
  final StudioSound sound;

  @override
  String get hash => sound.hash;

  @override
  bool operator ==(Object other) => other is TalkSound && other.sound == sound;

  @override
  int get hashCode => sound.hashCode;

  @override
  String toString() => "TalkSound(${sound.name})";
}

/// The sound of the folder's library a pick is pinned to, by its [hash]:
/// the library holds its row and audio, so a pin copies nothing into the
/// talk.
final class PinnedSound extends ClipSound {
  /// The library's sound of [hash].
  const PinnedSound(this.hash);

  @override
  final String hash;

  @override
  bool operator ==(Object other) => other is PinnedSound && other.hash == hash;

  @override
  int get hashCode => hash.hashCode;

  @override
  String toString() => "PinnedSound(${hash.substring(0, 12)})";
}

/// A pick's sound left to the library: one of its kind's group, picked
/// for each cue ([SoundLibrary.pick]).
final class AutoSound extends ClipSound {
  /// The library's pick.
  const AutoSound();

  @override
  String? get hash => null;

  @override
  bool operator ==(Object other) => other is AutoSound;

  @override
  int get hashCode => (AutoSound).hashCode;

  @override
  String toString() => "AutoSound()";
}

/// A [sound] that plays when the deck reaches a key: a stage, a beat or a
/// mark, every round of a loop for a key without its rounds
/// ([ScriptKey.covers]).
///
/// The clip starts [offset] after its key starts, which may be before it,
/// at [gain], and plays its sound from [fromIn] to [toIn]: where it cuts
/// the sound ([cutIn], [cutOut]), or else where its [track] plays a sound
/// ([ClipTrack.trimmed]). A row of the studio file's clips table
/// ([ClipField]), by its [id].
@immutable
class StudioClip {
  /// Creates the clip [id] on [track] of [sound], tied to [key].
  ///
  /// A clip on a track with one clip per key ([ClipTrack.onePerKey]), the
  /// voice and the pick, has its [key] as its id, and [id] is left out.
  /// Any other needs an [id] of one word without `/`, so it is never the
  /// id of a voice.
  ///
  /// Throws a [FormatException] when [key] is no key its track plays with
  /// ([ClipTrack.kinds]: only a sound, a pick or music may take a mark),
  /// [sound] is not of its track (a pick's is pinned or auto, any other's
  /// a talk's sound), the id is wrong, [gain] is no finite number, a fade is
  /// negative, [cutOut] lies past the end of the sound, or the clip keeps nothing of its
  /// sound.
  StudioClip({
    required ClipTrack track,
    required String key,
    required ClipSound sound,
    String? id,
    Duration offset = Duration.zero,
    double gain = 0,
    Duration? cutIn,
    Duration? cutOut,
    Duration fadeIn = Duration.zero,
    Duration fadeOut = Duration.zero,
    ClipFit? fit,
    Duration? length,
    bool loop = false,
    String? until,
    Duration? handover,
    bool muted = false,
  }) : this.of({
         ClipField.id: id,
         ClipField.key: key,
         ClipField.track: track.name,
         ClipField.offset: offset,
         ClipField.gain: gain,
         ClipField.cutIn: cutIn,
         ClipField.cutOut: cutOut,
         ClipField.fadeIn: fadeIn,
         ClipField.fadeOut: fadeOut,
         ClipField.fit: fit?.name,
         ClipField.length: length,
         ClipField.loop: loop,
         ClipField.until: until,
         ClipField.handover: handover,
         ClipField.muted: muted,
       }, sound);

  /// Creates the clip of [values], as a deck plays them, that plays
  /// [sound]; a value it lacks is its field's fallback, and the id of a
  /// clip of a track with one clip per key is its key.
  ///
  /// Throws a [FormatException] as the default constructor does, and when
  /// [values] name another sound than [sound].
  StudioClip.of(Map<ClipField, Object?> values, this.sound)
    : track = ClipTrack.parse("${values[ClipField.track]}"),
      values = Map.unmodifiable({
        for (final field in ClipField.values)
          field: values[field] ?? field.fallback,
        ClipField.sound: values[ClipField.sound] ?? sound.hash,
      }) {
    final picks = track == ClipTrack.pick;
    if (picks == (sound is TalkSound)) {
      throw FormatException(
        picks
            ? "The pick ${values[ClipField.id] ?? key} plays a sound of the "
                  "library, pinned or auto, not one of its talk"
            : "The ${track.name} clip ${values[ClipField.id] ?? key} needs a "
                  "sound of its talk; only a pick plays the library's",
      );
    }
    final audioAnchor =
        !track.onePerKey && (key == fixed || (parentId?.isNotEmpty ?? false));
    if (!audioAnchor &&
        (!ScriptKey.isKey(key) ||
            (ScriptKey.isMark(key) &&
                !track.kinds.contains(StudioKind.mark)))) {
      throw FormatException(
        '"$key" is no key a ${track.name} clip can be tied to: a '
        "${track.keysWord}, such as Launch/liftoff/climb"
        "${track.kinds.contains(StudioKind.mark) ? " or Launch/liftoff/climb@arrive" : ""}",
      );
    }
    if (this.values[ClipField.sound] != sound.hash) {
      throw FormatException(
        "The clip ${values[ClipField.id]} plays "
        "${this.values[ClipField.sound]}, not the sound "
        "${sound.hash ?? StudioTable.auto}",
      );
    }
    final given = values[ClipField.id];
    if (track.onePerKey && given != null && given != key) {
      throw FormatException(
        "A ${track.name} clip is the one of its key, so its id is its key "
        "$key, not $given",
      );
    }
    if (!track.onePerKey &&
        (given is! String || given.isEmpty || _badId.hasMatch(given))) {
      throw FormatException(
        '"${given ?? ""}" is no clip id: give it one '
        'word without "/"',
      );
    }
    if (!gain.isFinite) {
      throw FormatException("The clip $id has no gain: $gain");
    }
    if (fadeIn.isNegative || fadeOut.isNegative) {
      throw FormatException("The clip $id fades for less than no time");
    }
    if (values[ClipField.fit] case final String fit) ClipFit.parse(fit);
    if (length case final length? when length <= Duration.zero) {
      throw FormatException("The clip $id is stretched to no time at all");
    }
    if (!track.playsOn && (loop || until != null)) {
      throw FormatException(
        "The clip $id is no music: only music loops or plays until a key",
      );
    }
    if (until case final until? when !ScriptKey.isKey(until)) {
      throw FormatException(
        '"$until" is no key to stop at, such as Launch/liftoff',
      );
    }
    if (sound case TalkSound(:final sound)) {
      if (cutProblemIn(sound) case final problem?) {
        throw FormatException(problem);
      }
      return;
    }
    if (cutIn case final cutIn? when cutOut != null && cutIn >= cutOut!) {
      throw FormatException(
        "The clip $id keeps nothing of its sound: it plays from "
        "${cutIn.inMilliseconds}ms to ${cutOut!.inMilliseconds}ms",
      );
    }
  }

  /// The clip a row of the clips table holds, by column, with its sound
  /// from [sounds], the talk's by hash; a pick's sound is the library's,
  /// named by its hash ([PinnedSound]) or `auto` ([AutoSound]).
  ///
  /// Throws a [FormatException] when the row is no clip, such as one whose
  /// talk sound is not there or whose cut lies past its sound's end.
  factory StudioClip.ofRow(
    Map<String, Object?> row,
    Map<String, StudioSound> sounds,
  ) {
    final values = StudioTable.clips.valuesOf(row);
    return StudioClip.of(
      values,
      ClipTrack.parse("${values[ClipField.track]}").soundOf(
        values[ClipField.sound] as String?,
        sounds,
        clip: "${values[ClipField.id] ?? values[ClipField.key]}",
      ),
    );
  }

  static final _badId = RegExp(r"[\s/]");

  /// Every value of the clip, by its field, as a deck plays it.
  final Map<ClipField, Object?> values;

  /// The track it plays on.
  final ClipTrack track;

  /// The sound it plays: its talk's, or for a pick the library's, pinned
  /// or picked per cue.
  final ClipSound sound;

  /// The id of the clip in its talk, such as `tick`, or for a voice or a
  /// pick its key.
  String get id => switch (values[ClipField.id]) {
    final String id when !track.onePerKey => id,
    _ => key,
  };

  /// The key of the stage, beat or mark it plays with, such as
  /// `Launch/liftoff`.
  String get key => values[ClipField.key]! as String;

  /// An absolute offset on the talk clock. Script keys never start with a slash.
  static const fixed = "/time";

  /// A position relative to the start of the named audio clip.
  static String attachedTo(String id) => "/clip/$id";

  /// The parent clip, if this sound follows audio.
  String? get parentId => key.startsWith("/clip/") ? key.substring(6) : null;

  /// Resolves an attachment to its root. Invalid links in merged files stay silent.
  StudioClip? rootIn(Map<String, StudioClip> clips) {
    var current = this;
    final path = {id};
    while (current.parentId != null) {
      final parent = current.parentId!;
      final next = clips[parent];
      if (!path.add(parent) || next == null || next.track == ClipTrack.pick) {
        return null;
      }
      current = next;
    }
    return current;
  }

  /// Refuses new broken links before a write.
  void checkAttachment(Map<String, StudioClip> clips) {
    if (rootIn(clips) == null) {
      throw FormatException(
        "Cannot attach $id to $parentId. Choose an existing audio clip outside this chain.",
      );
    }
  }

  /// When it starts from the start of its key; negative to start before
  /// it, such as to land an impact on its frame.
  Duration get offset => values[ClipField.offset]! as Duration;

  /// Its gain in decibels, over the level it plays at by itself
  /// ([SoundBalance]): 0 leaves a sound or music at that level, and plays a
  /// voice as recorded.
  double get gain => values[ClipField.gain]! as double;

  /// Where in its sound it starts, in place of where its track starts a
  /// sound; null to leave that to the track.
  Duration? get cutIn => values[ClipField.cutIn] as Duration?;

  /// Where in its sound it stops, in place of where its track stops a
  /// sound; null to leave that to the track.
  Duration? get cutOut => values[ClipField.cutOut] as Duration?;

  /// How long it takes from silence to its own volume, from its start on.
  Duration get fadeIn => values[ClipField.fadeIn]! as Duration;

  /// How long it takes from its own volume to silence, up to its end.
  Duration get fadeOut => values[ClipField.fadeOut]! as Duration;

  /// How it fits its beat, or null to leave that to the kind it is a pick of
  /// ([SoundKind.ending]): the presenter's choice wins over the kind, and so
  /// does a [cutOut], which says where it stops.
  ClipFit? get fit => switch (values[ClipField.fit]) {
    final String fit => ClipFit.parse(fit),
    _ => null,
  };

  /// How long it lasts when it is stretched ([ClipFit.stretch]), or null to
  /// last until its beat ends.
  Duration? get length => values[ClipField.length] as Duration?;

  /// Whether a piece of music starts over each time it reached its end,
  /// until something stops it. Off by default.
  bool get loop => values[ClipField.loop]! as bool;

  /// The key whose start stops a piece of music, or null to let it play
  /// until it ends or the next piece starts.
  String? get until => values[ClipField.until] as String?;

  /// When its [until] stops it, for a piece that started at [start]: the
  /// first of [starts], which gives when each key of the play starts, that
  /// [until] names, in any round of a loop it names without one. Null when
  /// nothing stops it.
  Duration? stopAfter(Duration start, Map<String, Duration> starts) {
    final until = this.until;
    if (until == null) return null;
    return [
      for (final MapEntry(:key, value: at) in starts.entries)
        if (at > start && ScriptKey.covers(until, key)) at,
    ].minOrNull;
  }

  /// How long a piece of music takes to fade out where the next piece takes
  /// over or its [until] stops it.
  Duration get handover => values[ClipField.handover]! as Duration;

  /// Whether it is muted: it is kept, and plays nothing.
  bool get muted => values[ClipField.muted]! as bool;

  /// Where in [played] it starts playing: [cutIn], or where [played]
  /// starts sounding on a trimmed track, or its start; never past its end.
  Duration fromIn(StudioSound played) {
    final from = cutIn ?? (track.trimmed ? played.start : Duration.zero);
    return from > played.length ? played.length : from;
  }

  /// Where in [played] it stops playing: [cutOut], or where [played] stops
  /// sounding on a trimmed track, or its end; never past its end.
  Duration toIn(StudioSound played) {
    final to = cutOut ?? (track.trimmed ? played.end : played.length);
    return to > played.length ? played.length : to;
  }

  /// What is wrong with its cut of [played], or null when it keeps some of
  /// it: a cut out past its end, or a cut that keeps nothing of it. A
  /// clip's own sound is checked as it is made; a pick's is the library's,
  /// checked where the library is known ([StudioLayerPins.checkPickCut],
  /// [StudioLayerPins.pinning]).
  String? cutProblemIn(StudioSound played) {
    if (cutOut case final out? when out > played.length) {
      return "The clip $id cuts its sound ${played.name} at "
          "${out.inMilliseconds}ms, past its end at "
          "${played.length.inMilliseconds}ms";
    }
    final (from, to) = (fromIn(played), toIn(played));
    if (!from.isNegative && from < to) return null;
    return "The clip $id keeps nothing of its sound ${played.name}: it plays "
        "from ${(cutIn ?? from).inMilliseconds}ms to ${to.inMilliseconds}ms";
  }

  /// How long before its moment it starts to land on it as a pick of a kind
  /// that lands [landing], playing [played]: from where it starts playing to
  /// where [played] hits ([StudioSound.hit]). Nothing for a kind that lands
  /// by its start, a sound whose hit is not known and a cut that leaves the
  /// hit out.
  Duration leadIn(StudioSound played, SoundLanding landing) {
    final hit = played.hit;
    if (landing == SoundLanding.start || hit == null || hit >= toIn(played)) {
      return Duration.zero;
    }
    final lead = hit - fromIn(played);
    return lead.isNegative ? Duration.zero : lead;
  }

  /// When it ends from the start of its key, playing [played].
  Duration endIn(StudioSound played) => offset + toIn(played) - fromIn(played);

  /// The row of the clips table that holds it, by column.
  Map<String, Object?> toRow() =>
      StudioTable.clips.rowOf({...values, ClipField.id: id});

  /// This clip with [changes] in place of its own values, and [sound] in
  /// place of its sound. A clip that comes to a track with one clip per key
  /// takes its key as its id; one that leaves such a track takes the id
  /// [changes] give, or else one made of its key's last name
  /// ([clipIdFor]).
  ///
  /// Throws a [FormatException] when the clip it makes is no clip.
  StudioClip withValues(Map<ClipField, Object?> changes, {ClipSound? sound}) {
    final played = sound ?? this.sound;
    final next = {
      ...values,
      ClipField.id: id,
      ...changes,
      ClipField.sound: played.hash,
    };
    final track = ClipTrack.parse("${next[ClipField.track]}");
    if (track.onePerKey) {
      next[ClipField.id] = null;
    } else if (this.track.onePerKey && !changes.containsKey(ClipField.id)) {
      next[ClipField.id] = clipIdFor(switch (played) {
        TalkSound(:final sound) => sound.name,
        _ => key.split("/").last,
      });
    }
    return StudioClip.of(next, played);
  }

  /// Whether it changes nothing of what its track would play without it:
  /// a pick with no pin, nudge, gain, cut, fade, fit or mute.
  bool get isPlain =>
      sound is AutoSound &&
      offset == Duration.zero &&
      gain == 0 &&
      cutIn == null &&
      cutOut == null &&
      fadeIn == Duration.zero &&
      fadeOut == Duration.zero &&
      fit == null &&
      length == null &&
      !muted;

  /// This clip with [field] read from [text], as people write it ([show]);
  /// a sound is one of [sounds], the talk's, by its hash or name
  /// ([ClipTrack.soundNamed]): a pick's sound only a pin sets.
  ///
  /// Throws a [FormatException] saying how to write it when [text] does not
  /// read as a value of [field], or the clip it makes is no clip.
  StudioClip withText(
    ClipField field,
    String text, {
    required Map<String, StudioSound> sounds,
  }) => switch (field) {
    ClipField.sound => withValues(
      const {},
      sound: track.soundNamed(text, sounds),
    ),
    _ => withValues({field: StudioTable.clips.parse(field, text)}),
  };

  /// The value of [field] as people write it: what [withText] reads.
  String show(ClipField field) => StudioTable.clips.show(field, toRow())!;

  /// This clip with the values given in place of its own ([withValues]).
  StudioClip copyWith({
    String? id,
    ClipTrack? track,
    String? key,
    ClipSound? sound,
    Duration? offset,
    double? gain,
    Duration? Function()? cutIn,
    Duration? Function()? cutOut,
    Duration? fadeIn,
    Duration? fadeOut,
    ClipFit? Function()? fit,
    Duration? Function()? length,
    bool? loop,
    String? Function()? until,
    Duration? handover,
    bool? muted,
  }) => withValues({
    ClipField.id: ?id,
    ClipField.track: ?track?.name,
    ClipField.key: ?key,
    ClipField.offset: ?offset,
    ClipField.gain: ?gain,
    if (cutIn != null) ClipField.cutIn: cutIn(),
    if (cutOut != null) ClipField.cutOut: cutOut(),
    ClipField.fadeIn: ?fadeIn,
    ClipField.fadeOut: ?fadeOut,
    if (fit != null) ClipField.fit: fit()?.name,
    if (length != null) ClipField.length: length(),
    ClipField.loop: ?loop,
    if (until != null) ClipField.until: until(),
    ClipField.handover: ?handover,
    ClipField.muted: ?muted,
  }, sound: sound);

  @override
  bool operator ==(Object other) =>
      other is StudioClip &&
      other.sound == sound &&
      _equality.equals(other.toRow(), toRow());

  @override
  int get hashCode => Object.hash(sound, _equality.hash(toRow()));

  @override
  String toString() =>
      "StudioClip($id ${track.name} ${switch (sound) {
        TalkSound(:final sound) => sound.name,
        PinnedSound(:final hash) => "pinned ${hash.substring(0, 12)}",
        AutoSound() => "auto",
      }} on $key, offset ${offset.inMilliseconds}ms, ${gain}dB"
      "${muted ? ", muted" : ""})";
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
  /// The layer of [settings] and [clips], whose kinds play picks of
  /// [library]: a stage with a clip on a track that holds its stage
  /// ([ClipTrack.holdsStage]) and no hold set here holds until its clip
  /// ends ([StudioClip.end]), and never less than nothing. A hold set for
  /// the stage wins over its clip.
  StudioLayer(this.settings, this.clips, {this.library = SoundLibrary.none})
    : voiceHolds = _holds(settings, clips);

  /// The layer [toJson] wrote: what a build carries into an app or a web
  /// page, which have no studio file to read.
  ///
  /// Throws a [FormatException] for a row that is no sound or clip.
  factory StudioLayer.fromJson(Map<String, Object?> json) {
    List<Map<String, Object?>> rows(String name) => [
      for (final row in json[name] as List? ?? const [])
        (row as Map).cast<String, Object?>(),
    ];
    final sounds = {
      for (final row in rows("sounds"))
        if (StudioSound.ofRow(row) case final sound) sound.hash: sound,
    };
    return StudioLayer(
      Overrides.fromJson(
        (json["settings"] as Map? ?? const {}).cast<String, Object?>(),
      ),
      [for (final row in rows("clips")) StudioClip.ofRow(row, sounds)],
    );
  }

  /// The layer of a talk without a studio file.
  static final none = StudioLayer(Overrides.none, const []);

  /// The settings of the studio file.
  final Overrides settings;

  /// The clips of the studio file.
  final List<StudioClip> clips;

  /// The folder's sound library, whose groups the kinds a play hits pick
  /// their sounds from ([placeClips]). Not part of [toJson]: a build plays
  /// no sound.
  final SoundLibrary library;

  /// This layer with its kinds picking from [library].
  StudioLayer withLibrary(SoundLibrary library) =>
      StudioLayer(settings, clips, library: library);

  /// The holds the clips give the stages without a hold of their own.
  final Overrides voiceHolds;

  /// What a deck plays with over its own overrides: [settings] and
  /// [voiceHolds].
  late final Overrides overrides = settings.merge(voiceHolds);

  /// Whether the layer changes nothing a deck plays or a film mixes.
  bool get isEmpty => settings.isEmpty && clips.isEmpty;

  /// The talk's sounds its clips play, by hash: a pick's sound is the
  /// library's, so it is none of them.
  Map<String, StudioSound> get sounds => {
    for (final clip in clips)
      if (clip.sound case TalkSound(:final sound)) sound.hash: sound,
  };

  /// The layer as JSON: its settings ([Overrides.toJson]) and the rows of
  /// its sounds and clips, by column, as the studio file stores them.
  Map<String, Object?> toJson() => {
    "settings": settings.toJson(),
    "sounds": [for (final sound in sounds.values) sound.toRow()],
    "clips": [for (final clip in clips) clip.toRow()],
  };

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
          if (clip.sound case TalkSound(:final sound)
              when clip.track.holdsStage &&
                  settings.valueOf<Duration>(StudioSetting.hold, clip.key) ==
                      null)
            StudioSetting.hold.on(clip.key): clip.endIn(sound).isNegative
                ? Duration.zero
                : clip.endIn(sound),
      });

  @override
  bool operator ==(Object other) =>
      other is StudioLayer &&
      other.settings == settings &&
      other.library == library &&
      _sameClips(other.clips, clips);

  @override
  int get hashCode => Object.hash(settings, library, Object.hashAll(clips));

  static bool _sameClips(List<StudioClip> a, List<StudioClip> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}

/// The moment a stage, a beat or a mark started in a play: its [key], with
/// its rounds, which of the three it is ([kind]), and when, [at], on the
/// clock of the play. A beat's end is a mark of its own ([ScriptKey.end]).
typedef StudioCue = ({String key, StudioKind kind, Duration at});

/// The folders a placed clip's audio lives in: the talk's own folder, the
/// folder's sound library, whose audio every pick plays, and the talk's
/// cache of pitch shifts. The one way the studio, the film and the
/// launcher find a clip's audio ([pathOf]).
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
  /// out after a later clip took over.
  Duration get end {
    final whole = start + played;
    final faded = fadeAt;
    if (faded == null) return whole;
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

/// Where [clips] play for [cues], the stages, beats and marks a play
/// started and when, with the clips the play's code declares, [kinds]: the
/// sound kind each hit plays, by the key of its cue ([SoundHit.keyIn]).
/// In the order they start: the one placement of clips, for the timeline
/// and a film.
///
/// A clip plays only with a cue of a kind its track plays with
/// ([ClipTrack.kinds]), so a voice plays only with its stage, and for
/// every cue its key covers ([ScriptKey.covers]), so a key without its
/// rounds plays every round of its loop. A clip that plays on
/// ([ClipTrack.playsOn]), music, plays only for the first cue its key
/// covers, and plays on until it ends, the next clip of its track starts or
/// the key it stops at starts ([PlacedClip.until]). One that loops
/// ([StudioClip.loop]) goes on until then, or until the play ends after
/// [length]. A muted clip plays nothing.
///
/// A clip that plays with a beat, or with a mark of one, knows when that
/// beat ends ([PlacedClip.beatEnd]) from the cue of its end, and is cut or
/// stretched to it as it is to fit ([PlacedClip.fit]).
///
/// Each of [kinds] plays a pick ([ClipTrack.pick]) with its cue, which the
/// pick row of its key changes, the one whose key is the cue's own over
/// one that covers every round; a pick row no code declares plays nothing.
/// Its sound is the row's pin, from [library], or else one of the kind's
/// group ([SoundLibrary.pick]): seeded by the cue's key, so the studio and
/// a film agree, and never the sound the kind last played (a muted pick
/// plays none). A kind played again within [SoundLibrary.closeRepeat]
/// shifts its pitch by up to [SoundLibrary.mostCents]. A kind with no
/// sounds, and a pin the library does not hold, play nothing.
/// [includeMuted] keeps muted talk clips editable without letting them take
/// over from audible music.
///
/// A pick lands on its cue as its kind says ([SoundKind.landing]): a hit
/// starts before the cue, so its loudest moment falls on it, also when that
/// is before the talk starts. A clip of any other track starts where its
/// row puts it.
///
/// Every clip plays at the level its sound needs against the voice of
/// [clips] ([SoundBalance]), a pick with its kind's importance on top, so
/// [clips] are all those of the talk.
List<PlacedClip> placeClips(
  Iterable<StudioCue> cues,
  Iterable<StudioClip> clips, {
  Map<String, SoundKind> kinds = const {},
  SoundLibrary library = SoundLibrary.none,
  bool includeMuted = false,
  Duration? length,
}) {
  final balance = SoundBalance.of(clips);
  double levelOf(StudioClip clip, StudioSound sound) => balance.levelOf(
    sound,
    clip.track,
    plays: clip.toIn(sound) - clip.fromIn(sound),
  );
  final children = <String, List<StudioClip>>{};
  for (final clip in clips) {
    if (clip.parentId case final parent?) (children[parent] ??= []).add(clip);
  }
  final playing = [
    for (final clip in clips)
      if (clip.sound case TalkSound(
        :final sound,
      ) when clip.parentId == null && clip.key != StudioClip.fixed)
        (clip: clip, sound: sound),
  ];
  final ordered = [...cues]..sort((a, b) => a.at.compareTo(b.at));
  final starts = {for (final cue in ordered) cue.key: cue.at};
  final ends = {
    for (final cue in ordered)
      if (cue.kind == StudioKind.mark) cue.key: cue.at,
  };
  Duration? endOf(StudioCue cue) {
    if (cue.kind == StudioKind.stage) return null;
    final beat = cue.kind == StudioKind.beat
        ? cue.key
        : cue.key.substring(0, cue.key.lastIndexOf("@"));
    final end = ends[ScriptKey.end(beat)];
    return end != null && end > cue.at ? end : null;
  }

  final last = <String, ({String hash, Duration at})>{};
  final all = <PlacedClip>[];
  final roots = <PlacedClip>[
    for (final clip in clips)
      if (clip.key == StudioClip.fixed)
        if (clip.sound case TalkSound(:final sound))
          PlacedClip(
            clip,
            sound,
            clip.key,
            Duration.zero,
            level: levelOf(clip, sound),
            playEnd: length,
          ),
  ];
  for (final cue in ordered) {
    for (final (:clip, :sound) in playing) {
      if (!clip.track.kinds.contains(cue.kind)) continue;
      if (!ScriptKey.covers(clip.key, cue.key)) continue;
      roots.add(
        PlacedClip(
          clip,
          sound,
          cue.key,
          cue.at,
          level: levelOf(clip, sound),
          beatEnd: endOf(cue),
          playEnd: length,
        ),
      );
    }
    final kind = kinds[cue.key];
    if (kind == null) continue;
    final row = clips.pickRowOf(cue.key);
    if (row?.muted ?? false) continue;
    final before = last[kind.name];
    final sound = switch (row?.sound) {
      PinnedSound(:final hash) => library.sounds[hash],
      _ => library.pick(
        kind.name,
        cue.key,
        after: before?.hash,
        room: switch (endOf(cue)) {
          final end? when kind.ending == SoundEnding.beat => end - cue.at,
          _ => null,
        },
      ),
    };
    if (sound == null) continue;
    last[kind.name] = (hash: sound.hash, at: cue.at);
    final clip =
        row ??
        StudioClip(
          track: ClipTrack.pick,
          key: cue.key,
          sound: const AutoSound(),
        );
    all.add(
      PlacedClip(
        clip,
        sound,
        cue.key,
        cue.at,
        kind: kind,
        level: balance.levelOf(
          sound,
          ClipTrack.pick,
          plays: clip.toIn(sound) - clip.fromIn(sound),
          importance: kind.importance,
        ),
        cents: before != null && cue.at - before.at <= SoundLibrary.closeRepeat
            ? SoundLibrary.centsFor(cue.key)
            : 0,
        beatEnd: endOf(cue),
      ),
    );
  }
  final once = <String>{};
  for (var index = 0; index < roots.length; index++) {
    final parent = roots[index];
    if (parent.clip.track.playsOn && !once.add(parent.clip.id)) continue;
    if (includeMuted || !parent.clip.muted) all.add(parent);
    for (final child in children[parent.clip.id] ?? const <StudioClip>[]) {
      final sound = (child.sound as TalkSound).sound;
      roots.add(
        PlacedClip(
          child,
          sound,
          parent.key,
          parent.start,
          rootAt: parent.rootAt,
          level: levelOf(child, sound),
          playEnd: length,
        ),
      );
    }
  }
  all.sort((a, b) => a.start.compareTo(b.start));
  Duration? stopOf(PlacedClip placed, int index) {
    final next = all
        .skip(index + 1)
        .where(
          (next) =>
              !next.clip.muted &&
              next.clip.track == placed.clip.track &&
              next.start > placed.start,
        )
        .firstOrNull
        ?.start;
    final stop = placed.clip.stopAfter(placed.start, starts);
    if (stop == null || next == null) return stop ?? next;
    return stop < next ? stop : next;
  }

  return balance.shared([
    for (final (index, clip) in all.indexed)
      if (!clip.clip.track.playsOn)
        clip
      else
        switch (stopOf(clip, index)) {
          final stop? => clip.handedOver(stop),
          null => clip,
        },
  ]);
}

/// Finding the row of the pick track that changes a cue's pick.
extension PickRows on Iterable<StudioClip> {
  /// The row of the pick track that changes the pick of the cue of [key]:
  /// the row of [key] itself, or else one whose key covers it
  /// ([ScriptKey.covers]), such as the row of a key without its rounds for
  /// every round of a loop. The one lookup of [placeClips] and a pin
  /// ([StudioLayerPins.pinning]); null when no row changes it.
  StudioClip? pickRowOf(String key) =>
      where(
        (clip) => clip.track == ClipTrack.pick && clip.key == key,
      ).firstOrNull ??
      coveringPickRowOf(key);

  /// The row of the pick track whose key covers [key] without being it:
  /// what changes the pick of the cue of [key] once a row of [key] itself
  /// is gone.
  StudioClip? coveringPickRowOf(String key) => where(
    (clip) =>
        clip.track == ClipTrack.pick &&
        clip.key != key &&
        ScriptKey.covers(clip.key, key),
  ).firstOrNull;
}

/// An id for a clip of the sound called [name] that none of [taken] has:
/// the name in letters, digits, `_` and `-`, with a number after it when
/// that is taken, such as `my_take_2` for `my take`.
String clipIdFor(String name, [Iterable<String> taken = const []]) {
  final base = name.replaceAll(RegExp("[^A-Za-z0-9_-]+"), "_");
  final id = base.isEmpty ? "clip" : base;
  final used = taken.toSet();
  if (!used.contains(id)) return id;
  for (var count = 2; ; count++) {
    if (!used.contains("${id}_$count")) return "${id}_$count";
  }
}
