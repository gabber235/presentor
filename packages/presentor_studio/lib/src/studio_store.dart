import "dart:async";
import "dart:io";
import "dart:typed_data";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_conflict.dart";
import "package:presentor_studio/src/studio_file_exception.dart";
import "package:presentor_studio/src/studio_schema.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its settings, writes them, and
/// notices when another process writes it or replaces it.
///
/// Its tables are each described once ([StudioTable]), which gives their
/// schema and row codec. The `settings` table holds the cells of the
/// [Overrides] a deck plays with over its code, one row per key and
/// [StudioSetting], such as `Launch/liftoff`, `hold`, `6000`, each value as
/// its setting stores it ([StudioValue.store]). The `sounds` table holds
/// the audio files of the talk, by the sha256 of their bytes, and what was
/// measured of them ([StudioSound]); the `clips` table places a sound on a
/// key ([StudioClip]), one row per clip by its id, which for a voice is its
/// stage. A sound stays when no clip plays it any more ([unplayed]), so
/// sounds only grow on a branch and a merge never loses one a clip plays;
/// a change that removes them ([RowEdit.sound]) prunes them, on
/// purpose. The `conflicts` table holds what a git merge could not merge
/// ([StudioConflict]), until a write of that value or row resolves it.
/// Every write is one [StudioChange], written by [apply], which puts and
/// removes rows by their table's description.
/// A row this Presentor cannot read is kept out of what decks play and
/// reported ([broken]).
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
  /// on the next [refresh], which reports a file that stays so for longer
  /// than [replaceWait]. A file it cannot read, such as one of another
  /// schema than [schemaVersion] or a damaged one, never throws here: it is
  /// kept as [error], [changes] reports it, and the store opens that file
  /// again only once it changes.
  StudioStore.open(this.path, {this.schema = StudioSchema.talk}) {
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
  StudioStore.create(this.path, {this.schema = StudioSchema.talk}) {
    final exists = FileIdentity.of(path) != null;
    if (exists) _waitForWhole();
    _guard(path, () {
      final db = exists
          ? sqlite3.open(path, mode: OpenMode.readWrite)
          : sqlite3.open(path);
      try {
        _setUp(db);
        _checkSound(path, db);
        bringUp(db, path: path, schema: schema);
      } finally {
        db.close();
      }
    });
    _connect();
  }

  /// What [read] gives of the studio file at [path], read once without
  /// writing it: what `presentor studio show`, a build and the deck tool
  /// read. [read] sees no settings and no conflicts when no file is there.
  ///
  /// Throws a [StudioFileException] when the file cannot be read: of
  /// another schema, damaged, or no whole SQLite file within
  /// [replaceWait], such as an empty one.
  static T read<T>(
    String path,
    T Function(StudioStore store) read, {
    StudioSchema schema = StudioSchema.talk,
  }) {
    final store = StudioStore.open(path, schema: schema);
    try {
      if (store.error case final error?) throw error;
      if (exists(path) && store._db == null) {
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

  /// The version of the schema of a talk's studio file this store makes
  /// and reads ([StudioSchema.talk]).
  static final schemaVersion = StudioSchema.talk.version;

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

  /// The steps that bring a file from each version to the next: the first
  /// from 0 to 1, and so on. A new setting needs no step, since every
  /// setting is a row of the settings table ([StudioSetting]), and a new
  /// column needs none either: [bringUp] adds every column a table's
  /// description has and the file lacks ([StudioTable.alterations]). A step
  /// changes the data tables only by adding tables and columns, which the
  /// row merge of git takes from either side; the conflicts table is merge
  /// state, never merged ([StudioTable.conflicts]), so a step may make it
  /// anew, as the one to 3 does, and the one to 4 makes the clips table
  /// anew with every row it held, since a clip's sound may now be left to
  /// the library and SQLite cannot drop a NOT NULL. Version 1, a table per
  /// kind of timing, never left a development checkout, so its step makes
  /// nothing.
  static final List<void Function(Database db)> migrations = [
    (_) {},
    (db) => db
      ..execute(_creating(StudioTable.settings))
      ..execute(
        "CREATE TABLE IF NOT EXISTS conflicts (key TEXT NOT NULL, setting "
        "TEXT NOT NULL, base, ours, theirs, PRIMARY KEY (key, setting))",
      ),
    (db) {
      db
        ..execute(_creating(StudioTable.sounds))
        ..execute(_creating(StudioTable.clips));
      _typeConflicts(db);
    },
    _optionalSound,
  ];

  /// Makes the clips table of [db] anew when its sound is NOT NULL, with
  /// every row and column it holds, so a pick may leave its sound to the
  /// library ([ClipTrack.pick], [AutoSound]).
  static void _optionalSound(Database db) {
    final columns = db.select(
      "SELECT name, \"notnull\" FROM pragma_table_info('clips')",
    );
    final sound = columns
        .where((column) => column["name"] == ClipField.sound.columnName)
        .firstOrNull;
    if (sound == null || sound["notnull"] == 0) return;
    final kept = [
      for (final column in columns)
        if (StudioTable.clips.column(column["name"] as String) != null)
          column["name"] as String,
    ].join(", ");
    db
      ..execute("ALTER TABLE clips RENAME TO clips_before")
      ..execute(StudioTable.clips.schema)
      ..execute("INSERT INTO clips ($kept) SELECT $kept FROM clips_before")
      ..execute("DROP TABLE clips_before");
  }

  static String _creating(StudioTable table) =>
      table.schema.replaceFirst("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS ");

  /// Brings [db], a file of [schema], from its version up to [to], its
  /// schema's version without one, in one transaction; a file it makes
  /// takes the schema's application id.
  @visibleForTesting
  static void migrate(
    Database db, {
    int? to,
    StudioSchema schema = StudioSchema.talk,
  }) {
    final target = to ?? schema.version;
    if (db.userVersion >= target) return;
    db.execute("BEGIN IMMEDIATE");
    try {
      if (db.userVersion == 0 && schema.applicationId != 0) {
        db.execute("PRAGMA application_id = ${schema.applicationId}");
      }
      for (var version = db.userVersion; version < target; version++) {
        schema.migrations[version](db);
      }
      db
        ..userVersion = target
        ..execute("COMMIT");
    } on Object {
      db.execute("ROLLBACK");
      rethrow;
    }
  }

  /// Brings the open studio file [db] to [schemaVersion] ([migrations]),
  /// then adds every table and column the tables' descriptions have and it
  /// lacks: what a write does first, and what a git merge does to each of
  /// its sides before it merges them.
  ///
  /// Throws a [StudioFileException] for a file of a newer schema, or of
  /// another kind than [schema] ([StudioSchema.of]), naming it [path].
  static void bringUp(
    Database db, {
    required String path,
    StudioSchema schema = StudioSchema.talk,
  }) {
    final found = db.userVersion;
    _checkKind(db, path, schema);
    if (found > schema.version) {
      throw StudioFileException(
        path,
        StudioFileProblem.newer,
        "schema $found, this Presentor knows ${schema.version}",
      );
    }
    try {
      migrate(db, schema: schema);
    } on StateError catch (error) {
      throw StudioFileException(path, StudioFileProblem.older, error.message);
    }
    final changes = [
      for (final table in schema.tables)
        if (_columnsOf(db, table.name) case final columns)
          if (columns.isEmpty)
            _creating(table)
          else
            ...table.alterations(columns),
    ];
    if (changes.isEmpty) return;
    db.execute("BEGIN IMMEDIATE");
    try {
      changes.forEach(db.execute);
      db.execute("COMMIT");
    } on Object {
      db.execute("ROLLBACK");
      rethrow;
    }
  }

  /// Throws a [StudioFileException] when [db], a file that holds a
  /// schema, is of another kind than [schema], such as a sound library
  /// opened as a talk's studio file.
  static void _checkKind(Database db, String path, StudioSchema schema) {
    if (db.userVersion == 0) return;
    final kind = StudioSchema.of(db);
    if (kind == schema) return;
    throw StudioFileException(
      path,
      StudioFileProblem.unreadable,
      "it is a ${kind.name}, not a ${schema.name}",
    );
  }

  static Set<String> _columnsOf(Database db, String table) => {
    for (final row in db.select("SELECT name FROM pragma_table_info(?)", [
      table,
    ]))
      row["name"] as String,
  };

  /// Makes the conflicts table hold typed conflicts
  /// ([StudioTable.conflicts]), bringing over the conflicts of a file of
  /// version 2, each on a setting of a key, when it holds them as
  /// `(key, setting)`.
  ///
  /// Throws a [StateError] for a conflict of version 2 on a schema, which
  /// this Presentor no longer makes: the merge that left it is finished or
  /// aborted with the Presentor that made it.
  static void _typeConflicts(Database db) {
    final columns = _columnsOf(db, StudioTable.conflicts.name);
    if (columns.contains(ConflictField.table.columnName)) return;
    if (columns.isEmpty) {
      db.execute(_creating(StudioTable.conflicts));
      return;
    }
    final old = [
      for (final row in db.select(
        "SELECT key, setting, base, ours, theirs FROM conflicts",
      ))
        if (row["setting"] == _schemaConflict)
          throw StateError(
            "it holds a merge conflict on the schema of ${row["key"]}; finish "
            "or abort that merge with the Presentor that made it",
          )
        else
          StudioConflict(
            table: StudioTable.settings.name,
            key: [row["key"], row["setting"]],
            column: SettingField.value.columnName,
            base: row["base"],
            ours: row["ours"],
            theirs: row["theirs"],
          ),
    ];
    db
      ..execute("DROP TABLE conflicts")
      ..execute(_creating(StudioTable.conflicts));
    for (final conflict in old) {
      putConflict(db, conflict);
    }
  }

  /// What a conflict of version 2 on a schema names as its setting.
  static const _schemaConflict = "(schema)";

  /// Stores [conflict] in the conflicts table of [db], in place of one on
  /// the same value or row.
  static void putConflict(
    Database db,
    StudioConflict conflict, {
    String schema = "main",
  }) {
    final row = conflict.toRow();
    db.execute(
      "INSERT OR REPLACE INTO $schema.${StudioTable.conflicts.name} "
      "(${row.keys.join(", ")}) "
      "VALUES (${List.filled(row.length, "?").join(", ")})",
      row.values.toList(),
    );
  }

  /// The rows of the studio file [db] this Presentor cannot read, such as
  /// a clip that cuts past the end of its sound, as [broken] reports them.
  static List<StudioRowProblem> problemsIn(Database db) =>
      _readFrom(db).problems;

  /// The path of the file.
  final String path;

  /// The kind of studio file it is: a talk's, or the sound library.
  final StudioSchema schema;

  Database? _db;
  FileIdentity? _identity;
  FileIdentity? _failed;
  ({FileIdentity identity, Stopwatch since})? _halfway;
  StudioFileException? _error;
  int _dataVersion = 0;
  _Read _state = _Read.none;
  final _watchers = <Timer>{};

  /// What the file gives a deck, as last read: its settings and clips, and
  /// the holds its voice clips give ([StudioLayer]).
  StudioLayer get layer => _state.layer;

  /// The rows of the settings, sounds and clips tables as last read, those
  /// that do not read too: what a change is written onto
  /// ([StudioRows.apply]).
  StudioRows get rows => _state.rows;

  /// What a deck plays with over its own overrides, as the file was last
  /// read: its [settings], with a hold for every stage that has a voice
  /// clip and no hold set ([StudioLayer.overrides]).
  Overrides get overrides => _state.layer.overrides;

  /// Every setting in the file as last read. A row that does not read is
  /// left out and reported ([broken]).
  Overrides get settings => _state.layer.settings;

  /// Every sound in the file as last read, by hash. A row that does not
  /// read is left out and reported ([broken]).
  Map<String, StudioSound> get sounds => _state.sounds;

  /// The sound library the file holds as last read, for a file of the
  /// library ([StudioSchema.library]): its sounds and the groups of each
  /// kind.
  SoundLibrary get library => SoundLibrary.of(_state.rows);

  /// Writes [change] to the sound library this file holds, with the audio
  /// it adds copied into the library's folder, and the credits of what the
  /// library then holds ([SoundLibrary.creditsFile]).
  ///
  /// Throws what [apply] throws, and then leaves the credits alone.
  AppliedChange applyToLibrary(StudioChange change) {
    final applied = apply(change, folder: File(path).parent.path);
    writeCredits();
    return applied;
  }

  /// Writes the credits of every sound of the library beside its file.
  void writeCredits() => File(
    "${File(path).parent.path}/${SoundLibrary.creditsFile}",
  ).writeAsStringSync(library.credits);

  /// Every clip in the file as last read, by id. A row that does not read,
  /// such as one whose sound is gone, is left out and reported ([broken]).
  List<StudioClip> get clips => _state.layer.clips;

  /// The sounds in the file as last read that no clip plays and no note
  /// names ([StudioNote.keeps]), which stay until a change removes them ([RowEdit.sound]).
  List<StudioSound> get unplayed => _state.unplayed;

  /// The change that removes every sound no clip plays, as the file was
  /// last read, also one whose row does not read: the cleanup a presenter
  /// runs on purpose, such as on the main branch, since sounds otherwise
  /// only grow. Written ([apply]), its undo holds the sounds it removed
  /// that read, so their audio can go too; a sound a clip plays by then is
  /// skipped.
  StudioChange get pruning => StudioChange([
    for (final hash in {
      for (final sound in unplayed) sound.hash,
      for (final row in broken)
        if (row.table == StudioTable.sounds.name) "${row.key.first}",
    })
      RowEdit.sound(hash, null),
  ]);

  /// The rows of the file, as last read, that this Presentor cannot read:
  /// what is left out of [settings], [sounds] and [clips], and why.
  List<StudioRowProblem> get broken => _state.problems;

  /// What keeps a prune from knowing every sound the file needs, in words:
  /// each merge conflict on a clip or a note, whose other side can name a
  /// sound this one does not, and each clip, note or conflict that does not
  /// read.
  /// Empty when a prune is safe.
  List<String> get unsettled => [
    for (final conflict in conflicts)
      if (_naming[conflict.table] case final what?)
        "a merge conflict of the $what ${conflict.key.first}",
    for (final row in broken)
      if (_naming[row.table] case final what?)
        "a $what row that does not read: $row",
  ];

  static final _naming = {
    StudioTable.clips.name: "clip",
    StudioTable.notes.name: "note",
    StudioTable.conflicts.name: "merge conflict",
  };

  /// Why the store could not read the file at [path] the last time it
  /// tried, or null when it could, or no whole file was there.
  StudioFileException? get error => _error;

  /// The cells a git merge left in conflict, as last read, by key. One that
  /// does not read is left out and reported ([broken]).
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
    if (identity == null) return;
    if (!isWhole(path)) return _waitHalfway(identity);
    _halfway = null;
    try {
      _guard(path, () {
        connections++;
        final db = sqlite3.open(path, mode: OpenMode.readWrite);
        try {
          _setUp(db);
          _checkSound(path, db);
          _checkKind(db, path, schema);
          final found = db.userVersion;
          if (found != schema.version) {
            throw StudioFileException(
              path,
              found > schema.version
                  ? StudioFileProblem.newer
                  : StudioFileProblem.older,
              "schema $found, this Presentor knows ${schema.version}",
            );
          }
          final state = _readIn(db);
          _db?.close();
          _db = db;
          _state = state;
        } on Object {
          db.close();
          rethrow;
        }
      });
    } on StudioFileException catch (error) {
      _fail(identity, error);
      rethrow;
    }
    _identity = identity;
    _failed = null;
    _error = null;
    _dataVersion = _versionOf(_db!);
  }

  void _fail(FileIdentity identity, StudioFileException error) {
    _failed = identity;
    _error = error;
  }

  /// Lets a file that is not whole be, as git may be writing it, until it
  /// has been [identity] for longer than git takes ([replaceWait]).
  void _waitHalfway(FileIdentity identity) {
    if (_halfway?.identity != identity) {
      _halfway = (identity: identity, since: Stopwatch()..start());
      return;
    }
    if (_halfway!.since.elapsed < replaceWait) return;
    final error = _notWhole(path);
    _fail(identity, error);
    throw error;
  }

  static StudioFileException _notWhole(String path) => switch (FileIdentity.of(
    path,
  )?.size) {
    null => StudioFileException(
      path,
      StudioFileProblem.notWhole,
      "no file is there",
    ),
    0 => StudioFileException(path, StudioFileProblem.empty, "it holds nothing"),
    _ => StudioFileException(
      path,
      StudioFileProblem.notWhole,
      "it is cut short or no SQLite file",
    ),
  };

  /// Runs [open] on the file at [path], turning whatever keeps it from
  /// being read into a [StudioFileException].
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
    } on StudioFileException {
      rethrow;
    } on Object catch (error, stack) {
      Error.throwWithStackTrace(
        StudioFileException(path, StudioFileProblem.unreadable, "$error"),
        stack,
      );
    }
  }

  /// SQLITE_CORRUPT and SQLITE_NOTADB: a file whose pages make no sense.
  static const _corrupt = 11;
  static const _notADatabase = 26;

  /// Throws a [StudioFileException] when SQLite finds the file at [path]
  /// damaged.
  static void checkSound(String path) => _guard(path, () {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      _checkSound(path, db);
    } finally {
      db.close();
    }
  });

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

  /// The bytes of the studio file at [path], read while holding a SQLite
  /// shared lock, so no writer can be halfway through a transaction, waiting
  /// [wait], or else [busyTimeout], for one.
  ///
  /// Throws a [SqliteException] when the file is no SQLite file or a writer
  /// holds its lock for longer.
  static Uint8List bytesOf(String path, {Duration? wait}) {
    final db = sqlite3.open(path, mode: OpenMode.readWrite);
    try {
      db
        ..execute(
          "PRAGMA busy_timeout = ${(wait ?? busyTimeout).inMilliseconds}",
        )
        ..execute("BEGIN")
        ..select("SELECT count(*) FROM sqlite_master");
      final bytes = File(path).readAsBytesSync();
      db.execute("COMMIT");
      return bytes;
    } finally {
      db.close();
    }
  }

  void _waitForWhole() {
    final deadline = DateTime.now().add(replaceWait);
    while (FileIdentity.of(path) == null || !isWhole(path)) {
      if (DateTime.now().isAfter(deadline)) throw _notWhole(path);
      sleep(10.ms);
    }
  }

  static int _versionOf(Database db) =>
      db.select("PRAGMA data_version").first.values.first! as int;

  static _Read _readFrom(Database db) {
    final conflicts = <StudioConflict>[];
    final broken = <StudioRowProblem>[];
    for (final row in _rows(db, StudioTable.conflicts)) {
      try {
        conflicts.add(StudioConflict.ofRow(row));
      } on FormatException catch (error) {
        broken.add(
          StudioRowProblem(
            StudioTable.conflicts.name,
            StudioTable.conflicts.keyOf(row),
            error.message,
          ),
        );
      }
    }
    return _Read(_rowsIn(db), conflicts, broken);
  }

  static List<Map<String, Object?>> _rows(Database db, StudioTable table) => [
    if (_hasTable(db, table.name))
      for (final row in db.select(
        "SELECT * FROM ${table.name} ORDER BY "
        "${table.keys.map((key) => key.columnName).join(", ")}",
      ))
        {for (final column in row.keys) column: row[column]},
  ];

  static bool _hasTable(Database db, String name) => db.select(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  ).isNotEmpty;

  /// Called as a read of the open file starts, before it looks at the
  /// path: lets a test replace the file at that moment.
  @visibleForTesting
  static void Function(String path)? beforeRead;

  /// Reads the open file again. The identity of the file at [path] is taken
  /// before its rows, so a file replaced while they are read is seen on the
  /// next look; a file at [path] that is not the one the connection holds,
  /// by its inode, is opened in its place instead, so old rows are never
  /// kept as what the new file holds.
  void _read() {
    beforeRead?.call(path);
    final identity = FileIdentity.of(path);
    if (identity != null && identity.inode != _identity?.inode) {
      _connect();
      return;
    }
    final db = _db!;
    _identity = identity;
    _dataVersion = _versionOf(db);
    try {
      _state = _guard(path, () => _readIn(db));
    } on StudioFileException catch (error) {
      if (identity != null) _fail(identity, error);
      rethrow;
    }
    _error = null;
  }

  /// What [db] holds, read in one read transaction, so no writer commits
  /// between the rows of two tables.
  static _Read _readIn(Database db) {
    db.execute("BEGIN");
    try {
      return _readFrom(db);
    } finally {
      db.execute("COMMIT");
    }
  }

  /// Writes [change] in one transaction, the one way anything writes the
  /// file, and returns what it did ([update]).
  ///
  /// Throws what [update] throws.
  AppliedChange apply(StudioChange change, {String? folder}) =>
      update((_) => change, folder: folder);

  /// Writes the change [change] makes of what the file holds, worked out
  /// and written in one write transaction, so no other writer commits in
  /// between: what a command that changes a clip it reads does, such as
  /// `presentor studio clip set`. Returns what it did: the layer after it,
  /// the change that undoes it, what it skipped and how many rows it put
  /// or removed.
  ///
  /// What writing it does is [StudioRows.apply] on the rows the file holds:
  /// an edit that expects what the file holds ([RowEdit.were]) is written
  /// only where the file holds that, and skipped otherwise; a patch
  /// ([RowEdit.patch]) writes its columns onto the row the file holds, and
  /// is skipped where none is held or the row it makes does not read. A
  /// clip writes its sound when the file has none of its hash; the audio
  /// of a new sound ([StudioChange.audio]) is copied into [folder], the
  /// talk's folder, as [StudioSound.file] when no file
  /// is there yet, and that copy is taken out again when the change is not
  /// written. The source audio is never touched. Conflicts a merge left on
  /// what it writes are resolved, also where the file already holds the
  /// value written.
  ///
  /// Throws, and writes nothing, what [change] throws, a [FormatException]
  /// for a value a setting cannot hold, a key that cannot hold the setting
  /// it is given ([StudioSetting.check]; unsetting never checks the key)
  /// or a clip of a sound the file does not hold, a [FileSystemException]
  /// for audio that cannot be copied, and a [StudioFileException] when the
  /// studio file is gone, since a write never makes one.
  AppliedChange update(
    StudioChange Function(StudioHeld held) change, {
    String? folder,
  }) {
    final copied = <File>[];
    try {
      late _Applied applied;
      _write((db) {
        for (final file in copied) {
          if (file.existsSync()) file.deleteSync();
        }
        copied.clear();
        final held = _readFrom(db);
        final made = change((
          layer: held.layer,
          sounds: held.sounds,
          rows: held.rows,
        ));
        applied = _applyIn(db, made);
        _copyAudio(made, folder, copied);
      });
      return AppliedChange(
        rows: rows,
        undo: applied.undo,
        skipped: applied.skipped,
        count: applied.count,
      );
    } on Object {
      for (final file in copied) {
        if (file.existsSync()) file.deleteSync();
      }
      rethrow;
    }
  }

  /// Copies the audio of each new sound [change] brings into [folder], as
  /// [StudioSound.file], where no file is there yet, and adds each copy to
  /// [to].
  static void _copyAudio(StudioChange change, String? folder, List<File> to) {
    final brings = change.brings;
    for (final MapEntry(key: hash, value: source) in change.audio.entries) {
      final sound = brings[hash];
      if (sound == null) continue;
      if (folder == null) throw ArgumentError.notNull("folder");
      final target = File("$folder/${sound.file}");
      if (target.existsSync()) continue;
      target.parent.createSync(recursive: true);
      File(source).copySync(target.path);
      to.add(target);
    }
  }

  /// The rows of every data table [db] holds, of a talk's studio file or
  /// of the sound library ([StudioSchema]): all but the conflicts.
  static StudioRows _rowsIn(Database db) => StudioRows({
    for (final table in {...StudioTable.all, ...StudioTable.library})
      if (table != StudioTable.conflicts) table.name: _rows(db, table),
  });

  /// Writes [change] into [db]: works out what it does on the rows [db]
  /// holds ([StudioRows.apply]) and writes the rows it gives, by their
  /// table's description, then resolves the conflicts it keeps.
  static _Applied _applyIn(Database db, StudioChange change) {
    final applied = _rowsIn(db).apply(change);
    final batch = _Batch(db);
    for (final write in applied.writes) {
      switch (write) {
        case RowPut(:final table, :final row, :final columns):
          batch.put(table, row, columns: columns);
        case RowRemoval(:final table, :final key):
          batch.remove(table, key);
        case RowResolve(:final table, :final key, :final columns):
          batch.resolve(table, key, columns: columns);
      }
    }
    final skippedConflicts = [
      for (final conflict in change.keptConflicts)
        if (!_deleteConflict(db, conflict)) conflict,
    ];
    return (
      undo: applied.undo,
      skipped: StudioChange(
        applied.skipped.edits,
        keptConflicts: skippedConflicts,
        brings: change.brings,
      ),
      count: applied.count,
    );
  }

  /// Deletes the conflict on [on], or the row [on] names of the conflicts
  /// table itself, one that does not read; returns whether it was there.
  static bool _deleteConflict(Database db, ConflictOn on) {
    final row = StudioConflict(
      table: on.table,
      key: on.row,
      column: on.column,
      base: null,
      ours: null,
      theirs: null,
    ).toRow();
    final keys = [for (final key in StudioTable.conflicts.keys) key.columnName];
    final values = on.table == StudioTable.conflicts.name
        ? on.row
        : [for (final key in keys) row[key]];
    if (values.length != keys.length) return false;
    db.execute(
      "DELETE FROM conflicts WHERE "
      "${keys.map((key) => "$key IS ?").join(" AND ")}",
      values,
    );
    return db.updatedRows > 0;
  }

  /// Runs [change] in one write transaction on the file as it is now. A
  /// file replaced since the last look is opened
  /// first, and one being replaced is waited for ([replaceWait]); one
  /// replaced between that look and the write is opened and written again,
  /// since SQLite refuses to write a moved file. A write never makes a file.
  void _write(void Function(Database db) change) {
    for (var attempt = 0; ; attempt++) {
      final db = _current();
      try {
        db.execute("BEGIN IMMEDIATE");
        try {
          change(db);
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
      return;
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
    return _db ?? (throw _notWhole(path));
  }

  /// SQLITE_READONLY_DBMOVED: the file was renamed or deleted under the
  /// connection.
  static const _readonlyMoved = 1032;

  /// Looks once whether the file was written or replaced since it was last
  /// read, and reads it again if so; returns whether [settings], [clips],
  /// [conflicts] or [broken] changed.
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

  /// The [layer] each time it changes on disk, by this store or another
  /// process, looked at every [every] (about once a frame by default): a
  /// setting, or any value of a clip or its sound, such as the gain of a
  /// sound effect. A file the
  /// store cannot read, such as one of a newer schema, is reported once as
  /// a [StudioFileException] on the stream, which goes on, also for the
  /// [error] the store opened with.
  Stream<StudioLayer> changes({
    Duration every = const Duration(milliseconds: 16),
  }) {
    late StreamController<StudioLayer> controller;
    Timer? timer;
    var last = layer;
    controller = StreamController<StudioLayer>(
      onListen: () {
        last = layer;
        if (_error case final error?) controller.addError(error);
        timer = Timer.periodic(every, (_) {
          try {
            refresh();
          } on Object catch (error, stack) {
            controller.addError(error, stack);
            return;
          }
          if (layer == last) return;
          last = layer;
          controller.add(layer);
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

/// A row of a studio file this Presentor cannot read: the [table] it is
/// in, its primary [key], and the [problem] with it, such as a clip whose
/// sound is gone.
@immutable
class StudioRowProblem {
  /// The row [key] of [table], which does not read for [problem].
  const StudioRowProblem(this.table, this.key, this.problem);

  /// The table the row is in.
  final String table;

  /// The row's primary key, in the order of its key's columns.
  final List<Object?> key;

  /// Why it does not read.
  final String problem;

  static const _key = ListEquality<Object?>();

  @override
  bool operator ==(Object other) =>
      other is StudioRowProblem &&
      other.table == table &&
      _key.equals(other.key, key) &&
      other.problem == problem;

  @override
  int get hashCode => Object.hash(table, _key.hash(key), problem);

  @override
  String toString() => "$table ${key.join(" ")}: $problem";
}

/// What a store read last: what the file gives a deck, its sounds, its
/// conflicts and the rows it could not read.
@immutable
class _Read {
  const _Read(this.rows, this.conflicts, this.brokenConflicts);

  static final none = _Read(StudioRows.empty, const [], const []);

  final StudioRows rows;
  final List<StudioConflict> conflicts;
  final List<StudioRowProblem> brokenConflicts;

  StudioLayer get layer => rows.layer;

  Map<String, StudioSound> get sounds => rows.sounds;

  List<StudioSound> get unplayed {
    final played = {
      for (final row in rows.rowsOf(StudioTable.clips))
        row[ClipField.sound.columnName],
      for (final note in rows.notes) ...note.keeps,
    };
    return [
      for (final sound in sounds.values)
        if (!played.contains(sound.hash)) sound,
    ];
  }

  List<StudioRowProblem> get problems => [
    for (final (:table, :row, :why) in rows.unread)
      StudioRowProblem(table.name, table.keyOf(row), why),
    ...brokenConflicts,
  ];

  static const _conflicts = ListEquality<StudioConflict>();
  static const _broken = ListEquality<StudioRowProblem>();

  @override
  bool operator ==(Object other) =>
      other is _Read &&
      other.rows == rows &&
      _conflicts.equals(other.conflicts, conflicts) &&
      _broken.equals(other.brokenConflicts, brokenConflicts);

  @override
  int get hashCode => Object.hash(
    rows,
    _conflicts.hash(conflicts),
    _broken.hash(brokenConflicts),
  );
}

/// The rows one write transaction of a [StudioStore] puts and removes, by
/// the description of their table ([StudioTable]), each resolving the
/// conflicts a merge left on what it writes.
class _Batch {
  _Batch(this._db);

  final Database _db;

  /// Writes [row], by column as the file stores it, into [table] in place
  /// of the row of its key, and resolves the conflicts on it: one on the
  /// whole row, and one on a value of the [columns] named, or of any column
  /// when none are named.
  void put(
    StudioTable table,
    Map<String, Object?> row, {
    Iterable<String>? columns,
  }) {
    _db.execute(
      "INSERT OR REPLACE INTO ${table.name} (${row.keys.join(", ")}) "
      "VALUES (${List.filled(row.length, "?").join(", ")})",
      row.values.toList(),
    );
    resolve(table, table.keyOf(row), columns: columns?.toSet());
  }

  /// Removes the rows of [table] whose key starts with [key], such as every
  /// setting of a key for a key without its setting, and every conflict on
  /// them.
  void remove(StudioTable table, List<Object?> key) {
    final keys = table.keys.take(key.length);
    _db.execute(
      "DELETE FROM ${table.name} WHERE "
      "${keys.map((column) => "${column.columnName} = ?").join(" AND ")}",
      key,
    );
    resolve(table, key);
  }

  /// Deletes the conflicts on the rows of [table] whose key starts with
  /// [key]: every one, or only those on a whole row and on [columns].
  void resolve(StudioTable table, List<Object?> key, {Set<String>? columns}) {
    for (final conflict in StudioStore._readFrom(_db).conflicts) {
      if (conflict.table != table.name) continue;
      if (!const ListEquality<Object?>().equals(
        conflict.key.take(key.length).toList(),
        key,
      )) {
        continue;
      }
      if (columns != null &&
          conflict.column != null &&
          !columns.contains(conflict.column)) {
        continue;
      }
      StudioStore._deleteConflict(_db, (
        table: conflict.table,
        row: conflict.key,
        column: conflict.column,
      ));
    }
  }
}

/// What [StudioStore._applyIn] did.
typedef _Applied = ({StudioChange undo, StudioChange skipped, int count});

/// What a studio file holds as a change is worked out inside its write
/// ([StudioStore.update]): its [layer], every sound it holds, by hash,
/// and all of its [rows], such as its notes ([StudioRowNotes]).
typedef StudioHeld = ({
  StudioLayer layer,
  Map<String, StudioSound> sounds,
  StudioRows rows,
});
