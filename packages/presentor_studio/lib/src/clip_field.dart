import "package:presentor_timing/presentor_timing.dart";

/// A value of a [StudioClip]: a column of the studio file's clips table, by
/// the [column] it is stored in and the [word] `presentor studio clip`
/// names it by, such as `gain=-6dB`, and the [value] kind that reads,
/// shows and stores it, for the values that are times or gains.
enum ClipField {
  /// The track ([StudioClip.track]), written as `voice`, `sound` or `music`.
  track("track", "track"),

  /// The key it plays with ([StudioClip.key]).
  key("key", "key"),

  /// The sound it plays ([StudioClip.sound]), by its file, such as
  /// `audio/liftoff.wav`.
  sound("sound", "sound"),

  /// When it starts from its key ([StudioClip.offset]), written as `120ms`
  /// or `-0.2s`.
  offset("offset_ms", "offset", StudioValue.offset),

  /// Its gain in decibels ([StudioClip.gain]), written as `-6dB` or `-6`.
  gain("gain_db", "gain", StudioValue.decibels),

  /// Where it starts in its sound ([StudioClip.cutIn]), or `auto` for where
  /// its track starts a sound.
  cutIn("in_ms", "in", StudioValue.duration),

  /// Where it stops in its sound ([StudioClip.cutOut]), or `auto` for where
  /// its track stops a sound.
  cutOut("out_ms", "out", StudioValue.duration);

  const ClipField(this.column, this.word, [this.value]);

  /// The column of the clips table that stores it.
  final String column;

  /// What `presentor studio clip` calls it.
  final String word;

  /// The kind of value it holds, for a time or a gain.
  final StudioValue? value;

  /// What a cut written as this means: the track decides ([cutIn],
  /// [cutOut]).
  static const auto = "auto";

  /// The field stored in [column], or null for a column no field has.
  static ClipField? ofColumn(String column) =>
      values.where((field) => field.column == column).firstOrNull;

  /// The field `presentor studio clip` calls [word], or null.
  static ClipField? named(String word) =>
      values.where((field) => field.word == word).firstOrNull;

  /// [clip] with this field read from [text], as people write it; a sound
  /// is one of [sounds], by its file.
  ///
  /// Throws a [FormatException] saying how to write it when [text] does not
  /// read as a value of this field, or the clip it makes is no clip.
  StudioClip apply(
    StudioClip clip,
    String text, {
    required Map<String, StudioSound> sounds,
  }) => switch (this) {
    track => clip.copyWith(track: ClipTrack.parse(text)),
    key => clip.copyWith(key: text),
    sound => clip.copyWith(sound: soundNamed(text, sounds)),
    offset => clip.copyWith(offset: value!.parse(text) as Duration),
    gain => clip.copyWith(gain: value!.parse(text) as double),
    cutIn => clip.copyWith(cutIn: () => _cut(text)),
    cutOut => clip.copyWith(cutOut: () => _cut(text)),
  };

  /// The value of this field that [stored], as the clips table stores it,
  /// holds.
  ///
  /// Throws a [FormatException] when it holds none.
  T loaded<T extends Object>(Object? stored) =>
      value?.load(stored) as T? ??
      (throw FormatException("$stored is no $word of a clip"));

  Duration? _cut(String text) =>
      text == auto ? null : value!.parse(text) as Duration;

  /// This field of [clip], as people write it: what [apply] reads.
  String show(StudioClip clip) => showStored(rowOfClip(clip)[column])!;

  /// A value of this field as the clips table stores it, as people write
  /// it; null when it does not read as one.
  String? showStored(Object? stored) => switch ((this, stored)) {
    (track || key || sound, final String text) => text,
    (cutIn || cutOut, null) => auto,
    (_, _) => switch (value?.load(stored)) {
      final Object loaded => value!.show(loaded),
      null => null,
    },
  };

  /// The words that write every field of the clip [row] holds, as the
  /// clips table stores it, such as `track=sound gain=-6dB`; null when a
  /// value does not read.
  static List<String>? wordsOf(Map<String, Object?> row) {
    final words = <String>[];
    for (final field in values) {
      final shown = field.showStored(row[field.column]);
      if (shown == null) return null;
      words.add("${field.word}=$shown");
    }
    return words;
  }
}

/// The sound of [sounds] whose file is [file].
///
/// Throws a [FormatException] naming the sounds otherwise.
StudioSound soundNamed(String file, Map<String, StudioSound> sounds) =>
    sounds[file] ??
    (throw FormatException(
      'The talk has no sound "$file"; its sounds are '
      "${sounds.isEmpty ? "none" : sounds.keys.join(", ")}",
    ));

/// The clip a row of the clips table holds, by column, with its sound from
/// [sounds].
///
/// Throws a [FormatException] when the row is no clip, such as one whose
/// sound is not there.
StudioClip clipOfRow(
  Map<String, Object?> row,
  Map<String, StudioSound> sounds,
) {
  Object? at(ClipField field) => row[field.column];
  Duration? cut(ClipField field) => switch (at(field)) {
    null => null,
    final stored => field.loaded<Duration>(stored),
  };
  return StudioClip(
    id: row["id"] as String?,
    track: ClipTrack.parse("${at(ClipField.track)}"),
    key: "${at(ClipField.key)}",
    sound: soundNamed("${at(ClipField.sound)}", sounds),
    offset: ClipField.offset.loaded<Duration>(at(ClipField.offset)),
    gain: ClipField.gain.loaded<double>(at(ClipField.gain)),
    cutIn: cut(ClipField.cutIn),
    cutOut: cut(ClipField.cutOut),
  );
}

/// The row of the clips table that holds [clip], by column.
Map<String, Object?> rowOfClip(StudioClip clip) => {
  "id": clip.id,
  ClipField.track.column: clip.track.name,
  ClipField.key.column: clip.key,
  ClipField.sound.column: clip.sound.file,
  ClipField.offset.column: clip.offset.inMilliseconds,
  ClipField.gain.column: clip.gain,
  ClipField.cutIn.column: clip.cutIn?.inMilliseconds,
  ClipField.cutOut.column: clip.cutOut?.inMilliseconds,
};

/// The sound a row of the sounds table holds, by column.
///
/// Throws a [FormatException] when the row is no sound.
StudioSound soundOfRow(Map<String, Object?> row) {
  Duration at(String column) => switch (row[column]) {
    final int ms => ms.ms,
    final other => throw FormatException("$column is no time: $other"),
  };
  return StudioSound(
    file: row["file"]! as String,
    length: at("length_ms"),
    start: at("start_ms"),
    end: at("end_ms"),
  );
}

/// The row of the sounds table that holds [sound], by column.
Map<String, Object?> rowOfSound(StudioSound sound) => {
  "file": sound.file,
  "length_ms": sound.length.inMilliseconds,
  "start_ms": sound.start.inMilliseconds,
  "end_ms": sound.end.inMilliseconds,
};
