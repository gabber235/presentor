import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_setting.dart";

/// A column of a table of a talk's studio file, described once: the
/// [column] that stores it, the [word] `presentor studio` names it by, such
/// as `gain=-6dB`, and the [value] kind that reads, shows and stores it.
///
/// A table is the list of its columns ([StudioTable]); its schema, its row
/// codec, how a merge conflict on it reads and the commands that resolve
/// one all come from that list. So a new column is a new member of the
/// list and nowhere else, until something plays it.
abstract interface class StudioColumn {
  /// The column of the table that stores it.
  String get columnName;

  /// What `presentor studio` calls it.
  String get word;

  /// The kind of value it holds.
  StudioValue get kind;

  /// Whether it is part of the table's primary key.
  bool get isKey;

  /// Whether it may hold nothing, written as [StudioTable.auto]: the row's
  /// kind decides then, such as where a clip's track cuts its sound.
  bool get optional;

  /// What a row holds here, as a deck plays it, when it holds nothing, such
  /// as a row of a file made before the column was there.
  Object? get fallback;

  /// The table whose primary key this column holds, such as the sound a
  /// clip plays, or null.
  String? get references;
}

/// The columns of the settings table: one row per key and [StudioSetting],
/// with its value as that setting stores it ([StudioValue.store]).
enum SettingField implements StudioColumn {
  /// The key it is set for, such as `Launch/liftoff`.
  key("key", StudioValue.label, isKey: true),

  /// The name of its [StudioSetting], such as `hold`.
  setting("setting", StudioValue.label, isKey: true),

  /// Its value, of the kind its setting holds.
  value("value", StudioValue.raw);

  const SettingField(this.columnName, this.kind, {this.isKey = false});

  @override
  final String columnName;

  @override
  String get word => columnName;

  @override
  final StudioValue kind;

  @override
  final bool isKey;

  @override
  bool get optional => false;

  @override
  Object? get fallback => null;

  @override
  String? get references => null;
}

/// The columns of the sounds table: one row per audio file of the talk,
/// keyed by the sha256 of its bytes, with what was measured of it.
enum SoundField implements StudioColumn {
  /// The sha256 of the audio, in lowercase hex: the sound's id, the same
  /// for the same audio in every branch and every talk.
  hash("hash", "hash", StudioValue.label, isKey: true),

  /// What people call it, from the name of the file it was added from,
  /// such as `liftoff`.
  name("name", "name", StudioValue.label),

  /// The extension of its file, such as `wav`.
  format("format", "format", StudioValue.label),

  /// How long it is, as measured.
  length("length_ms", "length", StudioValue.duration),

  /// Where it starts sounding: its silence at the start ends.
  start("start_ms", "start", StudioValue.duration, fallback: Duration.zero),

  /// Where it stops sounding: its silence at the end starts.
  end("end_ms", "end", StudioValue.duration);

  const SoundField(
    this.columnName,
    this.word,
    this.kind, {
    this.isKey = false,
    this.fallback,
  });

  @override
  final String columnName;

  @override
  final String word;

  @override
  final StudioValue kind;

  @override
  final bool isKey;

  @override
  bool get optional => false;

  @override
  final Object? fallback;

  @override
  String? get references => null;
}

/// The columns of the clips table: one row per clip by its id, which for
/// a clip of a track with one clip per key is its key.
enum ClipField implements StudioColumn {
  /// Its id ([StudioClip.id]).
  id("id", "id", StudioValue.label, isKey: true),

  /// The key it plays with ([StudioClip.key]).
  key("key", "key", StudioValue.label),

  /// The track ([StudioClip.track]), written as `voice`, `sound` or `music`.
  track("track", "track", StudioValue.label),

  /// The sound it plays ([StudioClip.sound]), by its hash.
  sound("sound", "sound", StudioValue.label, references: "sounds"),

  /// When it starts from its key ([StudioClip.offset]), written as `120ms`
  /// or `-0.2s`.
  offset("offset_ms", "offset", StudioValue.offset, fallback: Duration.zero),

  /// Its gain in decibels ([StudioClip.gain]), written as `-6dB` or `-6`.
  gain("gain_db", "gain", StudioValue.decibels, fallback: 0.0),

  /// Where it starts in its sound ([StudioClip.cutIn]), or `auto` for where
  /// its track starts a sound.
  cutIn("in_ms", "in", StudioValue.duration, optional: true),

  /// Where it stops in its sound ([StudioClip.cutOut]), or `auto` for where
  /// its track stops a sound.
  cutOut("out_ms", "out", StudioValue.duration, optional: true);

  const ClipField(
    this.columnName,
    this.word,
    this.kind, {
    this.isKey = false,
    this.optional = false,
    this.fallback,
    this.references,
  });

  @override
  final String columnName;

  @override
  final String word;

  @override
  final StudioValue kind;

  @override
  final bool isKey;

  @override
  final bool optional;

  @override
  final Object? fallback;

  @override
  final String? references;
}

/// The columns of the conflicts table: what a git merge could not merge,
/// by the table, row key (as JSON) and column it is on (empty for a whole
/// row), with the value of each side as the file stores it.
enum ConflictField implements StudioColumn {
  /// The table, or for a schema conflict the name of what it is on.
  table("table_name", isKey: true),

  /// The primary key of the row, as a JSON list.
  row("row_key", isKey: true),

  /// The column, empty for a whole row.
  column("column_name", isKey: true),

  /// The value in the merge base.
  base("base"),

  /// Our value, which the file holds.
  ours("ours"),

  /// Their value.
  theirs("theirs");

  const ConflictField(this.columnName, {this.isKey = false});

  @override
  final String columnName;

  @override
  String get word => columnName;

  @override
  StudioValue get kind => isKey ? StudioValue.label : StudioValue.raw;

  @override
  final bool isKey;

  @override
  bool get optional => !isKey;

  @override
  Object? get fallback => null;

  @override
  String? get references => null;
}

/// A table of a talk's studio file, described once by its [columns]: its
/// [schema], the change that brings an older file's table to it
/// ([alterations]), its row codec ([rowOf], [valuesOf]), how a value reads
/// to people ([show], [wordsOf]) and the `presentor studio` words that
/// write one ([cellWords], [putWords], [removeWords]).
@immutable
class StudioTable<F extends StudioColumn> {
  /// Describes the table [name] of [columns], in their order in the file.
  /// A table with a [noun] is written by `presentor studio <noun> set`,
  /// `put` and `rm`; one with [facts] holds a row that is the same on every
  /// branch that has it, so a merge never conflicts on it.
  const StudioTable(this.name, this.columns, {this.noun, this.facts = false});

  /// What a value of an [StudioColumn.optional] column that holds nothing
  /// is written as.
  static const auto = "auto";

  /// The settings, `(key, setting) -> value`.
  static const settings = SettingsTable();

  /// The sounds, one per audio file by its hash ([StudioSound]).
  static const sounds = StudioTable<SoundField>(
    "sounds",
    SoundField.values,
    facts: true,
  );

  /// The clips, one per id ([StudioClip]).
  static const clips = StudioTable<ClipField>(
    "clips",
    ClipField.values,
    noun: "clip",
  );

  /// What a git merge left in conflict: merge state, never merged itself.
  static const conflicts = StudioTable<ConflictField>(
    "conflicts",
    ConflictField.values,
  );

  /// Every table of a talk's studio file, in the order a file is made.
  static const List<StudioTable> all = [settings, sounds, clips, conflicts];

  /// The table called [name], or null for one no table has.
  static StudioTable? called(String name) =>
      all.where((table) => table.name == name).firstOrNull;

  /// The name of the table.
  final String name;

  /// Its columns, in their order in the file.
  final List<F> columns;

  /// The word of `presentor studio` that writes its rows, such as `clip`,
  /// or null for a table no command writes.
  final String? noun;

  /// Whether a row is a fact of its key, such as what was measured of an
  /// audio file by its hash: every branch that has the row has the same
  /// one, so a merge keeps ours where the two differ.
  final bool facts;

  /// The columns of its primary key, in their order.
  List<F> get keys => [
    for (final column in columns)
      if (column.isKey) column,
  ];

  /// The column stored as [name], or null.
  F? column(String name) =>
      columns.where((column) => column.columnName == name).firstOrNull;

  /// The column `presentor studio` calls [word], or null.
  F? named(String word) =>
      columns.where((column) => column.word == word).firstOrNull;

  /// The statement that makes the table.
  String get schema =>
      "CREATE TABLE $name (${[for (final column in columns) column.definition, "PRIMARY KEY (${keys.map((key) => key.columnName).join(", ")})"].join(", ")})";

  /// The statements that add to a table of an older file, which has
  /// [existing] columns, every column it lacks.
  ///
  /// Throws a [StateError] for a missing column that can be added to no
  /// row: one of the key, or one that is neither optional nor has a
  /// fallback.
  List<String> alterations(Set<String> existing) => [
    for (final column in columns)
      if (!existing.contains(column.columnName))
        if (column.isKey || (!column.optional && column.fallback == null))
          throw StateError(
            "The column ${column.columnName} of $name cannot be added to an older "
            "file: give it a fallback or make it optional",
          )
        else
          "ALTER TABLE $name ADD COLUMN ${column.definition}",
  ];

  /// The row that holds [values], as a deck plays them, by column, as the
  /// file stores it.
  Map<String, Object?> rowOf(Map<F, Object?> values) => {
    for (final column in columns)
      column.columnName: switch (values[column]) {
        null => null,
        final value => column.kind.store(value),
      },
  };

  /// The values [row] holds, as a deck plays them, by column: a column the
  /// row lacks or leaves empty holds its fallback, or nothing when it is
  /// optional.
  ///
  /// Throws a [FormatException] naming the column whose value does not
  /// read.
  Map<F, Object?> valuesOf(Map<String, Object?> row) => {
    for (final column in columns)
      column: _valueOf(column, row[column.columnName]),
  };

  Object? _valueOf(F column, Object? stored) {
    if (stored == null) {
      if (column.fallback case final fallback?) return fallback;
      if (column.optional) return null;
      throw FormatException("A row of $name has no ${column.word}");
    }
    return column.kind.load(stored) ??
        (throw FormatException(
          '"$stored" is no ${column.word} of a row of $name',
        ));
  }

  /// The primary key of [row], in the order of [keys].
  List<Object?> keyOf(Map<String, Object?> row) => [
    for (final key in keys) row[key.columnName],
  ];

  /// [stored], a value of [column] as the file stores it, as people write
  /// it: [auto] for nothing in an optional column; null when it does not
  /// read.
  String? show(F column, Object? stored) {
    if (stored == null) return column.optional ? auto : null;
    return switch (column.kind.load(stored)) {
      null => null,
      final value => column.kind.show(value),
    };
  }

  /// [stored], the value of the column called [name] of the row [key], as
  /// people write it, or null when it does not read.
  String? showCell(List<Object?> key, String name, Object? stored) =>
      switch (column(name)) {
        final column? => show(column, stored),
        null => null,
      };

  /// The value [text] of [column] as people write it, as a deck plays it:
  /// nothing for [auto] in an optional column.
  ///
  /// Throws a [FormatException] when [text] does not read.
  Object? parse(F column, String text) =>
      column.optional && text == auto ? null : column.kind.parse(text);

  /// The words that write every column of [row] that is not of the key, as
  /// `<word>=<value>`, such as `track=sound gain=-6dB`; null when one does
  /// not read.
  List<String>? wordsOf(Map<String, Object?> row) {
    final words = <String>[];
    for (final column in columns) {
      if (column.isKey) continue;
      final shown = show(column, row[column.columnName]);
      if (shown == null) return null;
      words.add("${column.word}=$shown");
    }
    return words;
  }

  /// What a merge conflict on [column] of the row [key] is on, as people
  /// read it, such as `clips tick  gain`, or without a column the whole
  /// row, such as `clips tick`.
  String label(List<Object?> key, String? column) {
    final word = column == null ? null : this.column(column)?.word ?? column;
    return "$name ${key.join(" ")}${word == null ? "" : "  $word"}";
  }

  /// A side of a merge conflict on the row [key], as people read it: a
  /// value of [column], or a whole [side] row as its words; null when it
  /// does not read.
  String? showSide(List<Object?> key, String? column, Object? side) {
    if (column != null) return showCell(key, column, side);
    if (side is! Map<String, Object?>) return null;
    return wordsOf(side)?.join(" ");
  }

  /// The words after `presentor studio` that write [stored] into the column
  /// called [name] of the row [key] of [talk], or that remove the row when
  /// a column that must hold a value holds none; null when no command
  /// writes it.
  List<String>? cellWords(
    String talk,
    List<Object?> key,
    String name,
    Object? stored,
  ) {
    final column = this.column(name);
    if (noun == null || column == null) return null;
    if (stored == null && !column.optional) return removeWords(talk, key);
    final shown = show(column, stored);
    if (shown == null) return null;
    return [noun!, "set", talk, ...key.map(_word), "${column.word}=$shown"];
  }

  /// The words after `presentor studio` that write the whole [row] under
  /// [key] in [talk], in place of the row there; null when no command
  /// writes it.
  List<String>? putWords(
    String talk,
    List<Object?> key,
    Map<String, Object?> row,
  ) {
    final words = wordsOf(row);
    if (noun == null || words == null) return null;
    return [noun!, "put", talk, ...key.map(_word), ...words];
  }

  /// The words after `presentor studio` that remove the row [key] from
  /// [talk]; null when no command removes it.
  List<String>? removeWords(String talk, List<Object?> key) =>
      noun == null ? null : [noun!, "rm", talk, ...key.map(_word)];

  static String _word(Object? value) => "$value";

  @override
  String toString() => "StudioTable($name)";
}

/// The settings table: a row per key and setting, whose value is of the
/// kind of its setting ([StudioSetting.value]). It is set and unset by key
/// and setting, as `presentor studio set` and `unset` name them.
class SettingsTable extends StudioTable<SettingField> {
  /// The settings table.
  const SettingsTable() : super("settings", SettingField.values);

  @override
  String? showCell(List<Object?> key, String name, Object? stored) {
    final setting = _settingOf(key);
    if (name != SettingField.value.columnName || setting == null) {
      return super.showCell(key, name, stored);
    }
    return switch (setting.value.load(stored)) {
      null => null,
      final value => setting.value.show(value),
    };
  }

  @override
  String label(List<Object?> key, String? column) => key.join("  ");

  @override
  String? showSide(List<Object?> key, String? column, Object? side) =>
      column == null && side is Map<String, Object?>
      ? showCell(
          key,
          SettingField.value.columnName,
          side[SettingField.value.columnName],
        )
      : super.showSide(key, column, side);

  @override
  List<String>? cellWords(
    String talk,
    List<Object?> key,
    String name,
    Object? stored,
  ) {
    final setting = _settingOf(key);
    if (setting == null || name != SettingField.value.columnName) return null;
    if (stored == null) return removeWords(talk, key);
    final shown = showCell(key, name, stored);
    if (shown == null) return null;
    return ["set", talk, "${key.first}", "${setting.name}=$shown"];
  }

  @override
  List<String>? putWords(
    String talk,
    List<Object?> key,
    Map<String, Object?> row,
  ) => cellWords(
    talk,
    key,
    SettingField.value.columnName,
    row[SettingField.value.columnName],
  );

  @override
  List<String>? removeWords(String talk, List<Object?> key) =>
      _settingOf(key) == null ? null : ["unset", talk, key.join(":")];

  static StudioSetting? _settingOf(List<Object?> key) => switch (key) {
    [String(), final String name] => StudioSetting.named(name),
    _ => null,
  };
}

/// How a [StudioColumn] is made in the schema.
extension StudioColumnSchema on StudioColumn {
  /// Its definition in a `CREATE TABLE` statement, such as
  /// `gain_db REAL NOT NULL DEFAULT 0`.
  String get definition => [
    columnName,
    if (kind.sqlType.isNotEmpty) kind.sqlType,
    if (!optional) "NOT NULL",
    if (fallback case final fallback?) "DEFAULT ${_literal(fallback)}",
  ].join(" ");

  String _literal(Object fallback) => switch (kind.store(fallback)) {
    final double number when number == number.roundToDouble() =>
      "${number.round()}",
    final String text => "'${text.replaceAll("'", "''")}'",
    final stored => "$stored",
  };
}
