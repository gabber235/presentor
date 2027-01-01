import "dart:math";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_timing/src/sound_balance.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/sound_library.dart";
import "package:presentor_timing/src/studio_table.dart";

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
