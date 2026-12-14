import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// A value of a [StudioClip] that can be changed: a column of the studio
/// file's clips table, by the [column] it is stored in and the [word]
/// `presentor studio clip set` names it by, such as `gain=-6dB`.
enum ClipField {
  /// The track ([StudioClip.track]), written as `voice`, `sound` or `music`.
  track("track", "track"),

  /// The key it plays with ([StudioClip.key]).
  key("key", "key"),

  /// When it starts from its key ([StudioClip.offset]), written as `120ms`
  /// or `-0.2s`.
  offset("offset_ms", "offset"),

  /// Where it starts in its file ([StudioClip.trimIn]).
  trimIn("trim_in_ms", "in"),

  /// Where it stops in its file ([StudioClip.trimOut]), or `end`.
  trimOut("trim_out_ms", "out"),

  /// Its gain in decibels ([StudioClip.gain]), written as `-6dB` or `-6`.
  gain("gain_db", "gain");

  const ClipField(this.column, this.word);

  /// The column of the clips table that stores it.
  final String column;

  /// What `presentor studio clip set` calls it.
  final String word;

  /// The field stored in [column], or null for a column no field has.
  static ClipField? ofColumn(String column) =>
      values.where((field) => field.column == column).firstOrNull;

  /// The field `presentor studio clip set` calls [word], or null.
  static ClipField? named(String word) =>
      values.where((field) => field.word == word).firstOrNull;

  /// [clip] with this field read from [text], as people write it.
  ///
  /// Throws a [FormatException] saying how to write it when [text] does not
  /// read as a value of this field, or the clip it makes is no clip.
  StudioClip apply(StudioClip clip, String text) => switch (this) {
    track => clip.copyWith(
      track:
          ClipTrack.named(text) ??
          (throw FormatException(
            '"$text" is no track; the tracks are '
            "${ClipTrack.values.map((track) => track.name).join(", ")}",
          )),
    ),
    key => clip.copyWith(key: text),
    offset => clip.copyWith(offset: parseSignedDuration(text)),
    trimIn => clip.copyWith(trimIn: parseSignedDuration(text)),
    trimOut => clip.copyWith(
      trimOut: () => text == "end" ? null : parseSignedDuration(text),
    ),
    gain => clip.copyWith(gain: parseGain(text)),
  };

  /// This field of [clip], as people write it: what [apply] reads.
  String show(StudioClip clip) => switch (this) {
    track => clip.track.name,
    key => clip.key,
    offset => "${clip.offset.inMilliseconds}ms",
    trimIn => "${clip.trimIn.inMilliseconds}ms",
    trimOut => switch (clip.trimOut) {
      final out? => "${out.inMilliseconds}ms",
      null => "end",
    },
    gain => "${_number(clip.gain)}dB",
  };

  /// A value of this field as the clips table stores it, such as the SQL
  /// text a git merge conflict keeps of it, as people write it; null when
  /// it does not read as one.
  String? showStored(Object? stored) => switch ((this, stored)) {
    (track || key, final String text) => text,
    (offset || trimIn, final int ms) => "${ms}ms",
    (trimOut, null) => "end",
    (trimOut, final int ms) => "${ms}ms",
    (gain, final num db) => "${_number(db)}dB",
    _ => null,
  };

  static String _number(num value) =>
      value == value.roundToDouble() ? "${value.round()}" : "$value";
}

/// The [Duration] of [text], written as `120ms`, `1.5s` or `-0.2s`.
///
/// Throws a [FormatException] saying how to write it otherwise.
Duration parseSignedDuration(String text) {
  final trimmed = text.trim();
  final negative = trimmed.startsWith("-");
  final unsigned = trimmed.replaceFirst(RegExp("^[-+]"), "");
  final value = StudioValue.duration.parse(unsigned) as Duration;
  return negative ? -value : value;
}

/// The gain of [text] in decibels, written as `-6dB`, `-6db` or `-6`.
///
/// Throws a [FormatException] saying how to write it otherwise.
double parseGain(String text) =>
    double.tryParse(text.trim().replaceFirst(RegExp(r"[dD][bB]$"), "")) ??
    (throw FormatException('"$text" is no gain; write it as -6dB or 3dB'));

/// The clip a row of the clips table holds.
StudioClip clipOfRow(Row row) => StudioClip(
  id: row["id"] as String,
  track: ClipTrack.named(row["track"] as String) ?? ClipTrack.sound,
  file: row["file"] as String,
  key: row["key"] as String,
  length: (row["length_ms"] as int).ms,
  offset: (row["offset_ms"] as int).ms,
  trimIn: (row["trim_in_ms"] as int).ms,
  trimOut: (row["trim_out_ms"] as int?)?.ms,
  gain: (row["gain_db"] as num).toDouble(),
);

/// The values of [clip] for a row of the clips table, in the order of
/// [clipColumns].
List<Object?> rowOfClip(StudioClip clip) => [
  clip.id,
  clip.track.name,
  clip.file,
  clip.key,
  clip.offset.inMilliseconds,
  clip.trimIn.inMilliseconds,
  clip.trimOut?.inMilliseconds,
  clip.gain,
  clip.length.inMilliseconds,
];

/// The columns of the clips table, in the order [rowOfClip] gives them.
const clipColumns = [
  "id",
  "track",
  "file",
  "key",
  "offset_ms",
  "trim_in_ms",
  "trim_out_ms",
  "gain_db",
  "length_ms",
];
