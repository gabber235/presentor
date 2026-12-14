import "dart:async";
import "dart:convert";
import "dart:io";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_studio/src/clip_field.dart";
import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_conflict.dart";
import "package:presentor_studio/src/studio_file_exception.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its settings, writes them, and
/// notices when another process writes it or replaces it.
///
/// The file holds one table of settings, `settings (key, setting, value)`:
/// the cells of the [Overrides] a deck plays with over its code, one row
/// per key and [StudioSetting], such as `Launch/liftoff`, `hold`, `6000`,
/// each value as its setting stores it ([StudioValue.store]). Its `sounds`
/// table holds the audio files of the talk and what was measured of them
/// ([StudioSound]), one row per file; its `clips` table places a sound on
/// a key ([StudioClip]), one row per clip by its id, which for a voice is
/// its stage. Its `conflicts` table holds what a git merge could not merge
/// ([StudioConflict]), until a write of that value or row resolves it.
///
/// The file is plain SQLite with a rollback journal, never a write ahead
/// log, so the one file holds every committed row, as git needs it. Every
/// connection waits for another writer ([busyTimeout]) instead of failing.
///
/// The journal of a write stays in memory, never in a file next to it: a
/// journal on disk outlives a git checkout that replaces the file under
/// it, and the next connection would play the old file's pages into the
/// new one. The cost: a process killed in the middle of a save (between
/// its first written page and its commit, a few milliseconds) can leave
/// the file damaged. Git keeps the last committed copy, so what is lost is
/// what changed since that commit; every reader and writer reports such a
/// file as [StudioFileProblem.damaged], with the `git checkout` command
/// that restores it.
///
/// Another process can write the file, such as an agent through the
/// `presentor studio` commands, or replace it, such as git switching
/// branches, which unlinks the file, makes a new empty one and writes it.
/// [refresh] notices both: a write through SQLite's `data_version`, a
/// replaced file through its [FileIdentity], which an open connection does
/// not see since it keeps the old file open. A missing or half written file
/// is left alone until it is whole. Before every write the store looks too,
/// so a write never lands in a file git already replaced, and never makes
/// one. [changes] looks every frame.
class StudioStore {
  /// Follows the studio file at [path]: reads it when it is there and
  /// whole, and never makes or migrates it.
  ///
  /// While no whole file is at [path] (none yet, or one git is halfway
  /// writing), [overrides] stays [Overrides.none] and the store looks again
  /// on the next [refresh]. A file it cannot read, such as one of another
  /// schema than [schemaVersion] or a damaged one, never throws here: it is
  /// kept as [error], [changes] reports it, and the store opens that file
  /// again only once it changes.
  StudioStore.open(this.path) {
    try {
      _connect();
    } on StudioFileException catch (error) {
      _error = error;
    }
  }

  /// Opens the studio file at [path] to write it, making it when no file is
  /// there and bringing an older schema to [schemaVersion]: what the first
  /// `presentor studio set` of a talk does. Only this makes or migrates a
  /// file; every later look at it, after another process replaced it, only
  /// reads.
  ///
  /// Throws a [StudioFileException] for a file of a newer schema, a
  /// damaged one, and one that is not whole within [replaceWait], such as
  /// one git is writing.
  StudioStore.create(this.path) {
    final exists = FileIdentity.of(path) != null;
    if (exists) _waitForWhole();
    _guard(path, () {
      final db = exists
          ? sqlite3.open(path, mode: OpenMode.readWrite)
          : sqlite3.open(path);
      try {
        _setUp(db);
        _checkSound(path, db);
        _migrate(path, db);
      } finally {
        db.close();
      }
    });
    _connect();
  }

  /// What [read] gives of the studio file at [path], read once without
  /// writing it: what `presentor studio show`, a build and the deck tool
  /// read. [read] sees no settings and no conflicts when no file is there,
  /// or an empty one, as git makes it before it writes it.
  ///
  /// Throws a [StudioFileException] when the file cannot be read: of
  /// another schema, damaged, or with bytes that are no whole SQLite file
  /// within [replaceWait].
  static T read<T>(String path, T Function(StudioStore store) read) {
    final store = StudioStore.open(path);
    try {
      if (store.error case final error?) throw error;
      if (FileIdentity.of(path) case final identity?
          when identity.size > 0 && store._db == null) {
        store
          .._waitForWhole()
          .._connect();
      }
      return read(store);
    } finally {
      store.close();
    }
  }

  /// Whether a file, whole or not, is at [path].
  static bool exists(String path) => FileIdentity.of(path) != null;

  /// The name of a talk's studio file, in the talk's folder.
  static const file = "studio.db";

  /// The version of the schema this store makes and reads.
  static const schemaVersion = 3;

  /// How long a connection to a studio file waits for another writer
  /// before it fails, here and in the git merge driver and clean filter.
  static final busyTimeout = 5.seconds;

  /// How long a write waits for a whole file at [path] when there is none,
  /// such as while git checks out another one, before it fails.
  static final replaceWait = 2.seconds;

  /// How many times any store opened a connection to a file, to tell how
  /// often a store looks again at a file it cannot read.
  @visibleForTesting
  static int connections = 0;

  /// The table of settings, `(key, setting) -> value`.
  static const settingsTable = StudioConflict.settingsTable;

  /// The table of sounds, one row per [StudioSound] by its file.
  static const soundsTable = "sounds";

  /// The table of clips, one row per [StudioClip] by its id.
  static const clipsTable = "clips";

  /// The table of what a git merge left in conflict, one row per
  /// [StudioConflict] ([StudioConflict.toRow]).
  static const conflictsTable = "conflicts";

  /// The steps that bring a file from each version to the next: the first
  /// from 0 to 1, and so on. A new setting needs no step, since every
  /// setting is a row of [settingsTable] ([StudioSetting]); a step only
  /// adds tables and columns, which the row merge of git takes from either
  /// side. Version 1, a table per kind of timing, never left a development
  /// checkout, so its step makes nothing.
  static final List<void Function(Database db)> migrations = [
    (_) {},
    (db) => db
      ..execute(
        "CREATE TABLE IF NOT EXISTS $settingsTable (key TEXT NOT NULL, "
        "setting TEXT NOT NULL, value NOT NULL, PRIMARY KEY (key, setting))",
      )
      ..execute(
        "CREATE TABLE IF NOT EXISTS $conflictsTable (key TEXT NOT NULL, "
        "setting TEXT NOT NULL, base, ours, theirs, PRIMARY KEY (key, setting))",
      ),
    (db) {
      db
        ..execute(
          "CREATE TABLE IF NOT EXISTS $soundsTable (file TEXT NOT NULL "
          "PRIMARY KEY, length_ms INTEGER NOT NULL, start_ms INTEGER NOT NULL "
          "DEFAULT 0, end_ms INTEGER NOT NULL)",
        )
        ..execute(
          "CREATE TABLE IF NOT EXISTS $clipsTable (id TEXT NOT NULL PRIMARY "
          "KEY, key TEXT NOT NULL, track TEXT NOT NULL, sound TEXT NOT NULL, "
          "offset_ms INTEGER NOT NULL DEFAULT 0, gain_db REAL NOT NULL "
          "DEFAULT 0, in_ms INTEGER, out_ms INTEGER)",
        );
      _typeConflicts(db);
    },
  ];

  /// Brings [db] from its version up to [to], in one transaction.
  @visibleForTesting
  static void migrate(Database db, {int to = schemaVersion}) {
    if (db.userVersion >= to) return;
    db.execute("BEGIN IMMEDIATE");
    try {
      for (var version = db.userVersion; version < to; version++) {
        migrations[version](db);
      }
      db
        ..userVersion = to
        ..execute("COMMIT");
    } on Object {
      db.execute("ROLLBACK");
      rethrow;
    }
  }

  /// The statement that makes [conflictsTable] where it is missing, such as
  /// in a file of a merge that brings its first conflict.
  static const conflictsSchema =
      "CREATE TABLE IF NOT EXISTS $conflictsTable (table_name TEXT NOT NULL, "
      "row_key TEXT NOT NULL, column_name TEXT NOT NULL, base, ours, theirs, "
      "PRIMARY KEY (table_name, row_key, column_name))";

  /// Makes [conflictsTable] hold typed conflicts ([conflictsSchema]),
  /// bringing over the conflicts of a file of version 2, each a setting of
  /// a key or a schema, when it holds them as `(key, setting)`.
  static void _typeConflicts(Database db) {
    final columns = {
      for (final row in db.select("SELECT name FROM pragma_table_info(?)", [
        conflictsTable,
      ]))
        row["name"] as String,
    };
    if (columns.contains("table_name")) return;
    if (columns.isEmpty) {
      db.execute(conflictsSchema);
      return;
    }
    final old = [
      for (final row in db.select(
        "SELECT key, setting, base, ours, theirs FROM $conflictsTable",
      ))
        if (row["setting"] == "(schema)")
          StudioConflict.schema(
            row["key"]! as String,
            base: "${row["base"] ?? StudioConflict.absent}",
            ours: "${row["ours"] ?? StudioConflict.absent}",
            theirs: "${row["theirs"] ?? StudioConflict.absent}",
          )
        else
          StudioConflict.setting(
            row["key"]! as String,
            row["setting"]! as String,
            base: row["base"],
            ours: row["ours"],
            theirs: row["theirs"],
          ),
    ];
    db
      ..execute("DROP TABLE $conflictsTable")
      ..execute(conflictsSchema);
    for (final conflict in old) {
      putConflict(db, conflict);
    }
  }

  /// Stores [conflict] in the conflicts table of [db], in place of one on
  /// the same value or row.
  static void putConflict(
    Database db,
    StudioConflict conflict, {
    String schema = "main",
  }) {
    final row = conflict.toRow();
    db.execute(
      "INSERT OR REPLACE INTO $schema.$conflictsTable (${row.keys.join(", ")}) "
      "VALUES (${List.filled(row.length, "?").join(", ")})",
      row.values.toList(),
    );
  }

  /// The path of the file.
  final String path;

  Database? _db;
  FileIdentity? _identity;
  FileIdentity? _failed;
  StudioFileException? _error;
  int _dataVersion = 0;
  _Read _state = _Read.none;
  final _watchers = <Timer>{};

  /// What the file gives a deck, as last read: its settings and clips, and
  /// the holds its voice clips give ([StudioLayer]).
  StudioLayer get layer => _state.layer;

  /// What a deck plays with over its own overrides, as the file was last
  /// read: its [settings], with a hold for every stage that has a voice
  /// clip and no hold set ([StudioLayer.overrides]).
  Overrides get overrides => _state.layer.overrides;

  /// Every setting in the file as last read. A row of a setting this
  /// Presentor does not know is left out.
  Overrides get settings => _state.layer.settings;

  /// Every sound in the file as last read, by file. A row that reads as no
  /// sound is left out.
  Map<String, StudioSound> get sounds => _state.sounds;

  /// Every clip in the file as last read, by id. A row that reads as no
  /// clip, such as one a merge left marked or one whose sound is gone, is
  /// left out.
  List<StudioClip> get clips => _state.layer.clips;

  /// Why the store could not read the file at [path] the last time it
  /// tried, or null when it could, or no whole file was there.
  StudioFileException? get error => _error;

  /// The cells a git merge left in conflict, as last read, by key.
  List<StudioConflict> get conflicts => _state.conflicts;

  /// Waits for other writers, and keeps the rollback journal of a write in
  /// memory (see [StudioStore]).
  static void _setUp(Database db) {
    db
      ..execute("PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}")
      ..select("PRAGMA journal_mode = MEMORY");
  }

  /// Opens the whole file at [path] read write, without making or
  /// migrating it, and reads it; keeps the open connection and what it read
  /// when there is no whole file. When the file cannot be read it keeps
  /// them too, remembers the file as failed and throws a
  /// [StudioFileException].
  void _connect() {
    final identity = FileIdentity.of(path);
    if (identity == null || !isWhole(path)) return;
    try {
      _guard(path, () {
        connections++;
        final db = sqlite3.open(path, mode: OpenMode.readWrite);
        try {
          _setUp(db);
          _checkSound(path, db);
          final found = db.userVersion;
          if (found != schemaVersion) {
            throw StudioFileException(
              path,
              found > schemaVersion
                  ? StudioFileProblem.newer
                  : StudioFileProblem.older,
              "schema $found, this Presentor knows $schemaVersion",
            );
          }
          final state = _readFrom(db);
          _db?.close();
          _db = db;
          _state = state;
        } on Object {
          db.close();
          rethrow;
        }
      });
    } on StudioFileException catch (error) {
      _failed = identity;
      _error = error;
      rethrow;
    }
    _identity = identity;
    _failed = null;
    _error = null;
    _dataVersion = _versionOf(_db!);
  }

  /// Runs [open] on the file at [path], turning what SQLite says of a file
  /// it cannot read into a [StudioFileException].
  static T _guard<T>(String path, T Function() open) {
    try {
      return open();
    } on SqliteException catch (error) {
      final damaged = const {
        _corrupt,
        _notADatabase,
      }.contains(error.resultCode);
      throw StudioFileException(
        path,
        damaged ? StudioFileProblem.damaged : StudioFileProblem.unreadable,
        error.message,
      );
    }
  }

  /// SQLITE_CORRUPT and SQLITE_NOTADB: a file whose pages make no sense.
  static const _corrupt = 11;
  static const _notADatabase = 26;

  /// Throws a [StudioFileException] when SQLite finds the file damaged.
  static void _checkSound(String path, Database db) {
    final found = db.select("PRAGMA quick_check").first.values.first;
    if (found == "ok") return;
    throw StudioFileException(path, StudioFileProblem.damaged, "$found");
  }

  /// Whether the file at [path] is a whole SQLite file: its header is there
  /// and it is as long as the header says, so no one is halfway writing it,
  /// as git is while it checks a file out.
  static bool isWhole(String path) {
    final RandomAccessFile file;
    try {
      file = File(path).openSync();
    } on FileSystemException {
      return false;
    }
    try {
      final length = file.lengthSync();
      if (length < 100) return false;
      final header = file.readSync(100);
      if (header.length < 100) return false;
      for (var index = 0; index < _magic.length; index++) {
        if (header[index] != _magic.codeUnitAt(index)) return false;
      }
      final size = header[16] << 8 | header[17];
      final pageSize = size == 1 ? 65536 : size;
      final pages =
          header[28] << 24 | header[29] << 16 | header[30] << 8 | header[31];
      return pageSize >= 512 && pages > 0 && length >= pageSize * pages;
    } finally {
      file.closeSync();
    }
  }

  static const _magic = "SQLite format 3\u0000";

  void _waitForWhole() {
    final deadline = DateTime.now().add(replaceWait);
    while (FileIdentity.of(path) == null || !isWhole(path)) {
      if (DateTime.now().isAfter(deadline)) {
        throw StudioFileException(
          path,
          StudioFileProblem.notWhole,
          FileIdentity.of(path) == null
              ? "no file is there"
              : "it is cut short or no SQLite file",
        );
      }
      sleep(10.ms);
    }
  }

  static void _migrate(String path, Database db) {
    final found = db.userVersion;
    if (found > schemaVersion) {
      throw StudioFileException(
        path,
        StudioFileProblem.newer,
        "schema $found, this Presentor knows $schemaVersion",
      );
    }
    migrate(db);
  }

  static int _versionOf(Database db) =>
      db.select("PRAGMA data_version").first.values.first! as int;

  static _Read _readFrom(Database db) {
    final settings = <StudioCell, Object>{};
    for (final row in db.select(
      "SELECT key, setting, value FROM $settingsTable",
    )) {
      final setting = StudioSetting.named(row["setting"] as String);
      final value = setting?.value.load(row["value"]);
      if (setting == null || value == null) continue;
      settings[setting.on(row["key"] as String)] = value;
    }
    final sounds = <String, StudioSound>{
      for (final sound in [
        for (final row in _rows(db, soundsTable, "file")) ?_soundOf(row),
      ])
        sound.file: sound,
    };
    final clips = [
      for (final row in _rows(db, clipsTable, "id")) ?_clipOf(row, sounds),
    ];
    final conflicts = [
      for (final row in _rows(
        db,
        conflictsTable,
        "table_name, row_key, column_name",
      ))
        StudioConflict.ofRow(row),
    ];
    return _Read(StudioLayer(Overrides(settings), clips), sounds, conflicts);
  }

  static List<Map<String, Object?>> _rows(
    Database db,
    String table,
    String order,
  ) => [
    if (_hasTable(db, table))
      for (final row in db.select("SELECT * FROM $table ORDER BY $order"))
        {for (final column in row.keys) column: row[column]},
  ];

  static bool _hasTable(Database db, String name) => db.select(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  ).isNotEmpty;

  static StudioClip? _clipOf(
    Map<String, Object?> row,
    Map<String, StudioSound> sounds,
  ) {
    try {
      return clipOfRow(row, sounds);
    } on Object {
      return null;
    }
  }

  static StudioSound? _soundOf(Map<String, Object?> row) {
    try {
      return soundOfRow(row);
    } on Object {
      return null;
    }
  }

  void _read() {
    final db = _db!;
    _identity = FileIdentity.of(path);
    _dataVersion = _versionOf(db);
    _state = _readFrom(db);
  }

  /// Writes [values] in one transaction: each cell to its value as a deck
  /// plays it, or out of the file where the value is null, so it plays as
  /// its code again. A conflict a merge left on a cell is resolved by
  /// writing the cell. Returns how many rows changed.
  ///
  /// Throws a [FormatException] when a key cannot hold its setting
  /// ([StudioSetting.check]) or a value is not of its setting's kind, and
  /// writes nothing then.
  int write(Map<StudioCell, Object?> values) {
    for (final MapEntry(key: (:key, :setting), :value) in values.entries) {
      setting.check(key);
      if (value == null || setting.value.plays(value)) continue;
      throw FormatException(
        "$value is no ${setting.value.name} for the ${setting.name} of $key",
      );
    }
    return _write((db) {
      var changed = 0;
      for (final MapEntry(key: (:key, :setting), :value) in values.entries) {
        if (value == null) {
          db.execute(
            "DELETE FROM $settingsTable WHERE key = ? AND setting = ?",
            [key, setting.name],
          );
        } else {
          db.execute(
            "INSERT INTO $settingsTable (key, setting, value) VALUES (?, ?, ?) "
            "ON CONFLICT (key, setting) DO UPDATE SET value = excluded.value",
            [key, setting.name, setting.value.store(value)],
          );
        }
        changed += db.updatedRows;
        _resolve(db, settingsTable, [key, setting.name]);
      }
      return changed;
    });
  }

  /// Removes each of [cells], a key with one setting, or with null every
  /// setting of the key (also those this Presentor does not know), and
  /// resolves their conflicts, in one transaction; returns how many rows it
  /// removed.
  int unset(Iterable<(String, StudioSetting?)> cells) => _write((db) {
    var removed = 0;
    for (final (key, setting) in cells) {
      final where = setting == null ? "key = ?" : "key = ? AND setting = ?";
      final arguments = [key, ?setting?.name];
      db.execute("DELETE FROM $settingsTable WHERE $where", arguments);
      removed += db.updatedRows;
      db.execute(
        "DELETE FROM $conflictsTable WHERE table_name = ? AND "
        r"json_extract(row_key, '$[0]') = ? "
        "${setting == null ? "" : r"AND json_extract(row_key, '$[1]') = ?"}",
        [settingsTable, ...arguments],
      );
    }
    return removed;
  });

  /// Deletes the conflicts on the row [key] of [table]: every one, or only
  /// those on the whole row and on [columns].
  static void _resolve(
    Database db,
    String table,
    List<Object?> key, {
    Iterable<String>? columns,
  }) {
    final named = columns?.toList();
    db.execute(
      "DELETE FROM $conflictsTable WHERE table_name = ? AND row_key = ?"
      "${named == null ? "" : " AND column_name IN (${List.filled(named.length + 1, "?").join(", ")})"}",
      [
        table,
        jsonEncode(key),
        if (named != null) ...["", ...named],
      ],
    );
  }

  static void _insert(Database db, String table, Map<String, Object?> row) =>
      db.execute(
        "INSERT OR REPLACE INTO $table (${row.keys.join(", ")}) "
        "VALUES (${List.filled(row.length, "?").join(", ")})",
        row.values.toList(),
      );

  /// Writes each of [sounds] in one transaction, in place of the sound of
  /// its file, and resolves every conflict a merge left on it. Returns how
  /// many rows changed.
  int putSounds(Iterable<StudioSound> sounds) => _write((db) {
    var changed = 0;
    for (final sound in sounds) {
      _insert(db, soundsTable, rowOfSound(sound));
      changed += db.updatedRows;
      _resolve(db, soundsTable, [sound.file]);
    }
    return changed;
  });

  /// Removes the sounds of [files] and every conflict a merge left on them,
  /// in one transaction; returns how many it removed.
  ///
  /// Throws a [FormatException], and removes nothing, when a clip still
  /// plays one of them.
  int removeSounds(Iterable<String> files) => _write((db) {
    final gone = files.toSet();
    final playing = _inUse(db).intersection(gone);
    if (playing.isNotEmpty) {
      throw FormatException(
        "A clip still plays ${playing.join(", ")}, so it stays",
      );
    }
    var removed = 0;
    for (final file in gone) {
      db.execute("DELETE FROM $soundsTable WHERE file = ?", [file]);
      removed += db.updatedRows;
      _resolve(db, soundsTable, [file]);
    }
    return removed;
  });

  /// Writes [clips] in one transaction, in place of the clip of each id,
  /// with the [sounds] they need in place of the sound of each file, after
  /// removing the clips of [removing], such as the old id of a clip
  /// that moved to another, and resolves the conflicts a merge left on
  /// them: on a removed clip every one, on a written clip those on the
  /// whole clip and on its fields named in [fields] by its id, or on every
  /// field of a clip [fields] does not name. Then removes every sound no
  /// clip and no conflict names, and returns their files, so their audio
  /// can go too.
  ///
  /// Throws a [FormatException], and writes nothing, when a clip plays a
  /// sound the file does not hold.
  List<String> putClips(
    Iterable<StudioClip> clips, {
    Iterable<StudioSound> sounds = const [],
    Iterable<String> removing = const [],
    Map<String, Set<ClipField>> fields = const {},
  }) {
    final dropped = <String>[];
    _write((db) {
      for (final id in removing) {
        db.execute("DELETE FROM $clipsTable WHERE id = ?", [id]);
        _resolve(db, clipsTable, [id]);
      }
      for (final sound in sounds) {
        _insert(db, soundsTable, rowOfSound(sound));
        _resolve(db, soundsTable, [sound.file]);
      }
      final held = _held(db);
      for (final clip in clips) {
        if (!held.contains(clip.sound.file)) {
          throw FormatException(
            "The clip ${clip.id} plays ${clip.sound.file}, which is no sound "
            "of the talk",
          );
        }
        _insert(db, clipsTable, rowOfClip(clip));
        _resolve(db, clipsTable, [
          clip.id,
        ], columns: fields[clip.id]?.map((field) => field.column));
      }
      dropped.addAll(_prune(db));
      return 0;
    });
    return dropped;
  }

  /// Removes the clips of [ids] and every conflict a merge left on them, in
  /// one transaction, also for an id that has only conflicts and no clip
  /// left, then removes every sound no clip and no conflict names. Returns
  /// the files of those sounds, so their audio can go too.
  List<String> removeClips(Iterable<String> ids) =>
      putClips(const [], removing: ids);

  /// Removes [conflict] from the file, leaving what the file holds: our
  /// side. Returns whether it was there.
  bool resolve(StudioConflict conflict) =>
      _write((db) {
        final row = conflict.toRow();
        db.execute(
          "DELETE FROM $conflictsTable WHERE table_name = ? AND row_key = ? AND "
          "column_name = ?",
          [row["table_name"], row["row_key"], row["column_name"]],
        );
        return db.updatedRows;
      }) >
      0;

  static Set<String> _held(Database db) => {
    for (final row in db.select("SELECT file FROM $soundsTable"))
      row["file"] as String,
  };

  /// The files of the sounds a clip plays or a conflict names, as a sound
  /// or the sound of a clip.
  static Set<String> _inUse(Database db) {
    final named = <String>{
      for (final row in db.select("SELECT sound FROM $clipsTable"))
        "${row["sound"]}",
    };
    for (final row in _rows(db, conflictsTable, "table_name")) {
      final conflict = StudioConflict.ofRow(row);
      if (conflict.table == soundsTable) named.add("${conflict.key.first}");
      if (conflict.table != clipsTable) continue;
      for (final side in [conflict.base, conflict.ours, conflict.theirs]) {
        switch ((conflict.column, side)) {
          case (null, {"sound": final Object sound}):
            named.add("$sound");
          case ("sound", final String sound):
            named.add(sound);
        }
      }
    }
    return named;
  }

  static List<String> _prune(Database db) {
    final named = _inUse(db);
    final dropped = [
      for (final file in _held(db))
        if (!named.contains(file)) file,
    ];
    for (final file in dropped) {
      db.execute("DELETE FROM $soundsTable WHERE file = ?", [file]);
    }
    return dropped;
  }

  /// Runs [change] in one write transaction on the file as it is now, and
  /// returns what it returns. A file replaced since the last look is opened
  /// first, and one being replaced is waited for ([replaceWait]); one
  /// replaced between that look and the write is opened and written again,
  /// since SQLite refuses to write a moved file. A write never makes a file.
  int _write(int Function(Database db) change) {
    for (var attempt = 0; ; attempt++) {
      final db = _current();
      final int changed;
      try {
        db.execute("BEGIN IMMEDIATE");
        try {
          changed = change(db);
          db.execute("COMMIT");
        } on Object {
          if (!db.autocommit) db.execute("ROLLBACK");
          rethrow;
        }
      } on SqliteException catch (error) {
        if (error.extendedResultCode != _readonlyMoved || attempt > 2) rethrow;
        continue;
      }
      _read();
      return changed;
    }
  }

  /// The connection to the whole file at [path] as it is now, after waiting
  /// for one ([replaceWait]).
  Database _current() {
    _waitForWhole();
    if (FileIdentity.of(path) != _identity || _db == null) {
      _failed = null;
      _connect();
    }
    return _db ??
        (throw StudioFileException(
          path,
          StudioFileProblem.notWhole,
          "no file is there",
        ));
  }

  /// SQLITE_READONLY_DBMOVED: the file was renamed or deleted under the
  /// connection.
  static const _readonlyMoved = 1032;

  /// Looks once whether the file was written or replaced since it was last
  /// read, and reads it again if so; returns whether [settings], [clips] or
  /// [conflicts] changed.
  ///
  /// While no whole file is at [path], such as halfway through a git
  /// checkout, it keeps what it read last and looks again next time. A file
  /// it cannot read, such as one of a newer schema, throws a
  /// [StudioFileException] once; the store keeps what it read last and
  /// opens that file again only once it changes.
  bool refresh() {
    final before = _state;
    final identity = FileIdentity.of(path);
    if (identity == null || identity == _failed) return false;
    final db = _db;
    if (identity != _identity || db == null) {
      _connect();
    } else {
      if (_versionOf(db) == _dataVersion) return false;
      _read();
    }
    return _state != before;
  }

  /// The [overrides] each time they change on disk, by this store or
  /// another process, looked at every [every] (about once a frame by
  /// default). A file the store cannot read, such as one of a newer schema,
  /// is reported once as a [StudioFileException] on the stream, which goes
  /// on, also for the [error] the store opened with.
  Stream<Overrides> changes({
    Duration every = const Duration(milliseconds: 16),
  }) {
    late StreamController<Overrides> controller;
    Timer? timer;
    var last = overrides;
    controller = StreamController<Overrides>(
      onListen: () {
        last = overrides;
        if (_error case final error?) controller.addError(error);
        timer = Timer.periodic(every, (_) {
          try {
            refresh();
          } on Object catch (error, stack) {
            controller.addError(error, stack);
            return;
          }
          if (overrides == last) return;
          last = overrides;
          controller.add(last);
        });
        _watchers.add(timer!);
      },
      onCancel: () {
        timer?.cancel();
        _watchers.remove(timer);
      },
    );
    return controller.stream;
  }

  /// Stops every [changes] stream and closes the file.
  void close() {
    for (final timer in _watchers) {
      timer.cancel();
    }
    _watchers.clear();
    _db?.close();
    _db = null;
  }
}

/// What a store read last: what the file gives a deck, its sounds, and
/// its conflicts.
@immutable
class _Read {
  const _Read(this.layer, this.sounds, this.conflicts);

  static final none = _Read(StudioLayer.none, const {}, const []);

  final StudioLayer layer;
  final Map<String, StudioSound> sounds;
  final List<StudioConflict> conflicts;

  static const _sounds = MapEquality<String, StudioSound>();
  static const _conflicts = ListEquality<StudioConflict>();

  @override
  bool operator ==(Object other) =>
      other is _Read &&
      other.layer == layer &&
      _sounds.equals(other.sounds, sounds) &&
      _conflicts.equals(other.conflicts, conflicts);

  @override
  int get hashCode =>
      Object.hash(layer, _sounds.hash(sounds), _conflicts.hash(conflicts));
}
