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
abstract mixin class StudioColumn {
  /// The column of the table that stores it.
  String get columnName;

  /// What `presentor studio` calls it.
  String get word;

  /// The kind of value it holds, as the schema stores it.
  StudioValue get kind;

  /// The kind of value it holds in [row], by column as the file stores it:
  /// [kind], unless another column of the row decides it, such as the
  /// setting of a settings row; null when no kind of this Presentor reads
  /// it.
  StudioValue? kindIn(Map<String, Object?> row) => kind;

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

  /// The rows whose [references] name a row of the folder's sound library
  /// rather than of their own file: those whose [column] holds [value],
  /// such as a pick, whose sound is the library's. Null when every row
  /// names a row of its own file.
  ({StudioColumn column, String value})? get referencesLibraryWhen => null;

  /// The table of its own file whose row this column names in [row]:
  /// [references], or null for a row that names a row of the library
  /// ([referencesLibraryWhen]). The one rule every check of a file's links
  /// follows, in Dart.
  String? referencesIn(Map<String, Object?> row) {
    final library = referencesLibraryWhen;
    if (library != null && row[library.column.columnName] == library.value) {
      return null;
    }
    return references;
  }

  /// [referencesIn] as an SQL condition on a row: true where the column
  /// names a row of its own file.
  String get referencesHere => switch (referencesLibraryWhen) {
    final library? => "${library.column.columnName} IS NOT '${library.value}'",
    null => "1",
  };
}

/// The columns of the settings table: one row per key and [StudioSetting],
/// with its value as that setting stores it ([StudioValue.store]).
enum SettingField with StudioColumn {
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

  @override
  StudioValue? kindIn(Map<String, Object?> row) => switch (this) {
    setting when StudioSetting.named("${row[columnName]}") == null => null,
    value => StudioSetting.named("${row[setting.columnName]}")?.value,
    _ => kind,
  };
}

/// The columns of the sounds table: one row per audio file of the talk or
/// of the folder's sound library, keyed by the sha256 of its bytes, with
/// what was measured of it and, for a sound of the library, where it is
/// from.
enum SoundField with StudioColumn {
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
  end("end_ms", "end", StudioValue.duration),

  /// How loud it is where it sounds, in LUFS of short term loudness, as
  /// measured when it was added; nothing for a sound measured before.
  loudness("loudness_lufs", "loudness", StudioValue.decibels, optional: true),

  /// Its highest sample where it sounds, in dB of full scale, as measured
  /// when it was added; nothing for a sound measured before.
  peak("peak_dbfs", "peak", StudioValue.decibels, optional: true),

  /// Where it hits: the moment of its audio the ear places it at, as
  /// measured when it was added; nothing for a sound measured before.
  hit("hit_ms", "hit", StudioValue.duration, optional: true),

  /// Where it is from, such as the page of the pack it came in.
  source("source", "source", StudioValue.label, optional: true),

  /// Its license, such as `CC0-1.0`.
  license("license", "license", StudioValue.label, optional: true),

  /// Who made it.
  author("author", "author", StudioValue.label, optional: true);

  const SoundField(
    this.columnName,
    this.word,
    this.kind, {
    this.isKey = false,
    this.optional = false,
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
  final bool optional;

  @override
  final Object? fallback;

  @override
  String? get references => null;
}

/// The columns of the clips table: one row per clip by its id, which for
/// a clip of a track with one clip per key is its key.
enum ClipField with StudioColumn {
  /// Its id ([StudioClip.id]).
  id("id", "id", StudioValue.label, isKey: true),

  /// The key it plays with ([StudioClip.key]).
  key("key", "key", StudioValue.label),

  /// The track ([StudioClip.track]), written as `voice`, `sound` or `music`.
  track("track", "track", StudioValue.label),

  /// The sound it plays ([StudioClip.sound]), by its hash: a sound of the
  /// talk, or on the pick track one of the folder's library, or `auto`
  /// there for the one the library picks ([AutoSound]).
  sound(
    "sound",
    "sound",
    StudioValue.label,
    optional: true,
    references: "sounds",
  ),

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
  cutOut("out_ms", "out", StudioValue.duration, optional: true),

  /// How long it fades in from its start ([StudioClip.fadeIn]).
  fadeIn("fade_in_ms", "fadein", StudioValue.duration, fallback: Duration.zero),

  /// How long it fades out to its end ([StudioClip.fadeOut]).
  fadeOut(
    "fade_out_ms",
    "fadeout",
    StudioValue.duration,
    fallback: Duration.zero,
  ),

  /// How it fits what it plays with ([StudioClip.fit]), written as the name
  /// of a [ClipFit], such as `stretch`, or `auto` to leave it to the kind.
  fit("fit", "fit", StudioValue.label, optional: true),

  /// How long a stretched clip lasts ([StudioClip.length]), or `auto` for as
  /// long as its beat.
  length("length_ms", "length", StudioValue.duration, optional: true),

  /// Whether it plays again from its start once it ended
  /// ([StudioClip.loop]), written as `yes` or `no`.
  loop("loop", "loop", StudioValue.flag, fallback: false),

  /// The key of the stage, beat or mark where a piece of music stops
  /// ([StudioClip.until]), or `auto` to let it play on.
  until("until_key", "until", StudioValue.label, optional: true),

  /// How long a piece of music takes to fade out when it stops before its
  /// end ([StudioClip.handover]).
  handover(
    "handover_ms",
    "handover",
    StudioValue.duration,
    fallback: Duration(milliseconds: 300),
  ),

  /// Whether it is muted ([StudioClip.muted]), written as `yes` or `no`.
  muted("muted", "muted", StudioValue.flag, fallback: false);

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

  @override
  ({StudioColumn column, String value})? get referencesLibraryWhen =>
      this == sound ? (column: track, value: "pick") : null;
}

/// The columns of the notes table: one row per note of the presenter by its
/// id ([StudioNote]).
enum NoteField with StudioColumn {
  /// Its id ([StudioNote.id]).
  id("id", StudioValue.label, isKey: true),

  /// The key it hangs on ([StudioNote.key]).
  key("key", StudioValue.label),

  /// When it is from its key ([StudioNote.offset]).
  offset("offset", StudioValue.offset, fallback: Duration.zero),

  /// How long the part is that it is about ([StudioNote.length]).
  length("length", StudioValue.duration, optional: true),

  /// The clip it is about ([StudioNote.clip]).
  clip("clip", StudioValue.label, optional: true),

  /// What the presenter wrote ([StudioNote.text]).
  text("text", StudioValue.label, optional: true),

  /// Whose turn it is ([StudioNote.state]), written as `open` or `check`.
  state("state", StudioValue.label, fallback: "open"),

  /// What whoever answered it wrote ([StudioNote.reply]).
  reply("reply", StudioValue.label, optional: true),

  /// The clip before the first answer ([StudioNote.before]).
  before("before", StudioValue.label, optional: true),

  /// The sounds offered for it ([StudioNote.sounds]), by hash.
  sounds("sounds", StudioValue.label, optional: true);

  const NoteField(
    this.word,
    this.kind, {
    this.isKey = false,
    this.optional = false,
    this.fallback,
  });

  @override
  String get columnName => switch (this) {
    offset || length => "${word}_ms",
    _ => word,
  };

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
  String? get references => null;
}

/// The columns of the groups table of the folder's sound library: one row
/// per sound of a kind's group, by the kind's name and the sound's hash.
enum GroupField with StudioColumn {
  /// The name of the kind whose group it is ([SoundKind.name]), such as
  /// `whoosh`.
  group("kind", "kind", isKey: true),

  /// The sound, by its hash.
  sound("sound", "sound", isKey: true, references: "sounds");

  const GroupField(
    this.columnName,
    this.word, {
    this.isKey = false,
    this.references,
  });

  @override
  final String columnName;

  @override
  final String word;

  @override
  StudioValue get kind => StudioValue.label;

  @override
  final bool isKey;

  @override
  bool get optional => false;

  @override
  Object? get fallback => null;

  @override
  final String? references;
}

/// The columns of the conflicts table: what a git merge could not merge,
/// by the table, row key (as JSON) and column it is on (empty for a whole
/// row), with the value of each side as the file stores it.
enum ConflictField with StudioColumn {
  /// The table it is on.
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
  theirs("theirs"),

  /// The versions later merges added, as a JSON list, or nothing without
  /// any.
  more("more");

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
/// to people ([show], [wordsOf]) and, through its [commands], the
/// `presentor studio` words that write one ([cellWords], [putWords],
/// [removeWords]).
@immutable
class StudioTable<F extends StudioColumn> {
  /// Describes the table [name] of [columns], in their order in the file.
  /// A table with [commands] is written by `presentor studio`; one with
  /// [facts] holds a row that is the same on every branch that has it, so
  /// a merge never conflicts on it.
  const StudioTable(
    this.name,
    this.columns, {
    this.commands,
    this.facts = false,
  });

  /// What a value of an [StudioColumn.optional] column that holds nothing
  /// is written as.
  static const auto = "auto";

  /// The settings, `(key, setting) -> value`, set and unset by key and
  /// setting.
  static const settings = StudioTable<SettingField>(
    "settings",
    SettingField.values,
    commands: SettingCommands(),
  );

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
    commands: NounCommands("clip"),
  );

  /// The notes of the presenter, one per id ([StudioNote]).
  static const notes = StudioTable<NoteField>(
    "notes",
    NoteField.values,
    commands: NounCommands("note", removal: "done"),
  );

  /// What a git merge left in conflict: the versions still open of each
  /// value or row, which a later merge merges as versions, not as rows.
  static const conflicts = StudioTable<ConflictField>(
    "conflicts",
    ConflictField.values,
  );

  /// The groups of the folder's sound library: which sounds are of which
  /// kind ([GroupField]). A row has only its key, so a merge only adds and
  /// removes rows and never conflicts.
  static const groups = StudioTable<GroupField>("groups", GroupField.values);

  /// Every table of a talk's studio file, in the order a file is made.
  static const List<StudioTable> all = [
    settings,
    sounds,
    clips,
    notes,
    conflicts,
  ];

  /// Every table of the folder's sound library file, in the order a file
  /// is made.
  static const List<StudioTable> library = [sounds, groups, conflicts];

  /// The table called [name], of a studio file or of the sound library, or
  /// null for one no table has.
  static StudioTable? called(String name) =>
      [...all, groups].where((table) => table.name == name).firstOrNull;

  /// The name of the table.
  final String name;

  /// Its columns, in their order in the file.
  final List<F> columns;

  /// How `presentor studio` names its rows and writes them, or null for a
  /// table no command writes.
  final StudioCommands? commands;

  /// Whether a row is a fact of its key, such as what was measured of an
  /// audio file by its hash: every branch that has the row has the same
  /// one, so a merge keeps ours where the two differ.
  final bool facts;

  /// Its one column that is not of the key, so that a row and its value are
  /// one thing to choose, such as a setting, or null for a table with more.
  F? get only => columns.where((column) => !column.isKey).singleOrNull;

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
  Map<String, Object?> rowOf(Map<F, Object?> values) {
    final row = <String, Object?>{
      for (final column in columns) column.columnName: values[column],
    };
    return {
      for (final column in columns)
        column.columnName: switch ((values[column], column.kindIn(row))) {
          (null, _) => null,
          (final value?, final kind?) => kind.store(value),
          (final value?, null) => value,
        },
    };
  }

  /// The values [row] holds, as a deck plays them, by column: a column the
  /// row lacks or leaves empty holds its fallback, or nothing when it is
  /// optional.
  ///
  /// Throws a [FormatException] naming the column whose value does not
  /// read.
  Map<F, Object?> valuesOf(Map<String, Object?> row) => {
    for (final column in columns) column: _valueOf(column, row),
  };

  Object? _valueOf(F column, Map<String, Object?> row) {
    final stored = row[column.columnName];
    if (stored == null) {
      if (column.fallback case final fallback?) return fallback;
      if (column.optional) return null;
      throw FormatException("A row of $name has no ${column.word}");
    }
    return column.kindIn(row)?.load(stored) ??
        (throw FormatException(
          '"$stored" is no ${column.word} of a row of $name',
        ));
  }

  /// The primary key of [row], in the order of [keys].
  List<Object?> keyOf(Map<String, Object?> row) => [
    for (final key in keys) row[key.columnName],
  ];

  /// The row of the key [key] with [stored] in the column called [name],
  /// by column: what decides how that value reads.
  Map<String, Object?> _cell(List<Object?> key, String name, Object? stored) =>
      {
        for (final (index, column) in keys.indexed)
          column.columnName: key.elementAtOrNull(index),
        name: stored,
      };

  /// The value of [column] in [row], as the file stores it, as people
  /// write it: [auto] for nothing in an optional column; null when it does
  /// not read.
  String? show(F column, Map<String, Object?> row) {
    final stored = row[column.columnName];
    if (stored == null) return column.optional ? auto : null;
    final kind = column.kindIn(row);
    return switch (kind?.load(stored)) {
      null => null,
      final value => kind!.show(value),
    };
  }

  /// [stored], the value of the column called [name] of the row [key], as
  /// people write it, or null when it does not read.
  String? showCell(List<Object?> key, String name, Object? stored) =>
      switch (column(name)) {
        final column? => show(column, _cell(key, name, stored)),
        null => null,
      };

  /// The value [text] of [column] as people write it, as a deck plays it:
  /// nothing for [auto] in an optional column.
  ///
  /// Throws a [FormatException] when [text] does not read.
  Object? parse(F column, String text) =>
      column.optional && text == auto ? null : column.kind.parse(text);

  /// Every column of [row] that is not of the key as people write it, by
  /// its word, such as `{track: sound, gain: -6dB}`; null when one does not
  /// read.
  Map<String, String>? shownOf(Map<String, Object?> row) {
    final shown = <String, String>{};
    for (final column in columns) {
      if (column.isKey) continue;
      final value = show(column, row);
      if (value == null) return null;
      shown[column.word] = value;
    }
    return shown;
  }

  /// The words that write every column of [row] that is not of the key, as
  /// `<word>=<value>`, such as `track=sound gain=-6dB`; null when one does
  /// not read.
  List<String>? wordsOf(Map<String, Object?> row) => switch (shownOf(row)) {
    null => null,
    final shown => [
      for (final MapEntry(:key, :value) in shown.entries) "$key=$value",
    ],
  };

  /// What a merge conflict on [column] of the row [key] is on, as people
  /// read it, such as `clips tick  gain`, or without a column the whole
  /// row, such as `clips tick`.
  String label(List<Object?> key, String? column) {
    if (commands?.label(key) case final label?) return label;
    final word = column == null ? null : this.column(column)?.word ?? column;
    return "$name ${key.join(" ")}${word == null ? "" : "  $word"}";
  }

  /// A side of a merge conflict on the row [key], as people read it: a
  /// value of [column], or a whole [side] row; null when it does not read.
  String? showSide(List<Object?> key, String? column, Object? side) {
    if (column != null) return showCell(key, column, side);
    if (side is! Map<String, Object?>) return null;
    final shown = shownOf(side);
    if (shown == null) return null;
    return commands?.showRow(shown) ??
        [
          for (final MapEntry(:key, :value) in shown.entries) "$key=$value",
        ].join(" ");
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
    final commands = this.commands;
    if (commands == null || column == null || column.isKey) return null;
    if (stored == null && !column.optional) return removeWords(talk, key);
    final shown = showCell(key, name, stored);
    if (shown == null) return null;
    return commands.set(talk, key, column.word, shown);
  }

  /// The words after `presentor studio` that write the whole [row] under
  /// [key] in [talk], in place of the row there; null when no command
  /// writes it.
  List<String>? putWords(
    String talk,
    List<Object?> key,
    Map<String, Object?> row,
  ) {
    final shown = shownOf(row);
    if (commands == null || shown == null) return null;
    return commands!.put(talk, key, shown);
  }

  /// The words after `presentor studio` that remove the row [key] from
  /// [talk]; null when no command removes it.
  List<String>? removeWords(String talk, List<Object?> key) =>
      commands?.remove(talk, key);

  @override
  String toString() => "StudioTable($name)";
}

/// How `presentor studio` names the rows of a table and the words that
/// write them, after `presentor studio`: one value of a row ([set]), a
/// whole row ([put]) and its removal ([remove]).
@immutable
sealed class StudioCommands {
  const StudioCommands();

  /// What a row [key] is called in a conflict, or null to name it by its
  /// table and key.
  String? label(List<Object?> key) => null;

  /// A whole row as people read it, from the values it [shown] by word, or
  /// null to show them as `<word>=<value>`.
  String? showRow(Map<String, String> shown) => null;

  /// The words that set the value called [word] of the row [key] of
  /// [talk] to [shown].
  List<String> set(String talk, List<Object?> key, String word, String shown);

  /// The words that write the row [key] of [talk] with the values [shown]
  /// by word.
  List<String> put(String talk, List<Object?> key, Map<String, String> shown);

  /// The words that remove the row [key] from [talk].
  List<String> remove(String talk, List<Object?> key);
}

/// The commands of a table whose rows are named by a [noun], such as
/// `presentor studio clip set`, `clip put` and `clip rm`.
class NounCommands extends StudioCommands {
  /// The commands `presentor studio <noun> set`, `put` and [removal].
  const NounCommands(this.noun, {this.removal = "rm"});

  /// The word of `presentor studio` that writes the rows, such as `clip`.
  final String noun;

  /// The word that removes a row, such as `rm`.
  final String removal;

  @override
  List<String> set(String talk, List<Object?> key, String word, String shown) =>
      [noun, "set", talk, ...key.map(_word), "$word=$shown"];

  @override
  List<String> put(String talk, List<Object?> key, Map<String, String> shown) =>
      [
        noun,
        "put",
        talk,
        ...key.map(_word),
        for (final MapEntry(:key, :value) in shown.entries) "$key=$value",
      ];

  @override
  List<String> remove(String talk, List<Object?> key) => [
    noun,
    removal,
    talk,
    ...key.map(_word),
  ];

  static String _word(Object? value) => "$value";
}

/// The commands of the settings table, `presentor studio set` and `unset`,
/// which name a row by its key and setting, such as
/// `set intro Launch/intro hold=6s` and `unset intro Launch/intro:hold`.
class SettingCommands extends StudioCommands {
  /// The commands `presentor studio set` and `unset`.
  const SettingCommands();

  @override
  String label(List<Object?> key) => key.join("  ");

  @override
  String? showRow(Map<String, String> shown) => shown[SettingField.value.word];

  @override
  List<String> set(String talk, List<Object?> key, String word, String shown) =>
      ["set", talk, "${key.first}", "${key.last}=$shown"];

  @override
  List<String> put(String talk, List<Object?> key, Map<String, String> shown) =>
      set(talk, key, SettingField.value.word, shown[SettingField.value.word]!);

  @override
  List<String> remove(String talk, List<Object?> key) => [
    "unset",
    talk,
    key.join(":"),
  ];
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
