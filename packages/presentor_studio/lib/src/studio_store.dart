import "dart:async";
import "dart:io";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_conflict.dart";
import "package:presentor_studio/src/studio_file_exception.dart";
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
/// a change that removes them ([StudioChange.sounds]) prunes them, on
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
        bringUp(db, path: path);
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

  /// The steps that bring a file from each version to the next: the first
  /// from 0 to 1, and so on. A new setting needs no step, since every
  /// setting is a row of the settings table ([StudioSetting]), and a new
  /// column needs none either: [bringUp] adds every column a table's
  /// description has and the file lacks ([StudioTable.alterations]). A step
  /// changes the data tables only by adding tables and columns, which the
  /// row merge of git takes from either side; the conflicts table is merge
  /// state, never merged ([StudioTable.conflicts]), so a step may make it
  /// anew, as the one to 3 does. Version 1, a table per kind of timing,
  /// never left a development checkout, so its step makes nothing.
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
  ];

  static String _creating(StudioTable table) =>
      table.schema.replaceFirst("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS ");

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

  /// Brings the open studio file [db] to [schemaVersion] ([migrations]),
  /// then adds every table and column the tables' descriptions have and it
  /// lacks: what a write does first, and what a git merge does to each of
  /// its sides before it merges them.
  ///
  /// Throws a [StudioFileException] for a file of a newer schema, naming it
  /// [path].
  static void bringUp(Database db, {required String path}) {
    final found = db.userVersion;
    if (found > schemaVersion) {
      throw StudioFileException(
        path,
        StudioFileProblem.newer,
        "schema $found, this Presentor knows $schemaVersion",
      );
    }
    try {
      migrate(db);
    } on StateError catch (error) {
      throw StudioFileException(path, StudioFileProblem.older, error.message);
    }
    final changes = [
      for (final table in StudioTable.all)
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

  /// Every setting in the file as last read. A row that does not read is
  /// left out and reported ([broken]).
  Overrides get settings => _state.layer.settings;

  /// Every sound in the file as last read, by hash. A row that does not
  /// read is left out and reported ([broken]).
  Map<String, StudioSound> get sounds => _state.sounds;

  /// Every clip in the file as last read, by id. A row that does not read,
  /// such as one whose sound is gone, is left out and reported ([broken]).
  List<StudioClip> get clips => _state.layer.clips;

  /// The sounds in the file as last read that no clip plays, which stay
  /// until a change removes them ([StudioChange.sounds]).
  List<StudioSound> get unplayed => _state.unplayed;

  /// The change that removes every sound no clip plays, as the file was
  /// last read, also one whose row does not read: the cleanup a presenter
  /// runs on purpose, such as on the main branch, since sounds otherwise
  /// only grow. Written ([apply]), its undo holds the sounds it removed
  /// that read, so their audio can go too; a sound a clip plays by then is
  /// skipped.
  StudioChange get pruning => StudioChange(
    sounds: {
      for (final sound in unplayed) sound.hash: null,
      for (final row in broken)
        if (row.table == StudioTable.sounds.name) "${row.key.first}": null,
    },
  );

  /// The rows of the file, as last read, that this Presentor cannot read:
  /// what is left out of [settings], [sounds] and [clips], and why.
  List<StudioRowProblem> get broken => _state.problems;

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

  static int _versionOf(Database db) =>
      db.select("PRAGMA data_version").first.values.first! as int;

  static _Read _readFrom(Database db) {
    final problems = <StudioRowProblem>[];
    final settings = <StudioCell, Object>{
      for (final values in [
        for (final row in _rows(db, StudioTable.settings))
          ?_readRow(
            StudioTable.settings,
            row,
            problems,
            StudioTable.settings.valuesOf,
          ),
      ])
        StudioSetting.named(
          values[SettingField.setting]! as String,
        )!.on(values[SettingField.key]! as String): values[SettingField.value]!,
    };
    final sounds = <String, StudioSound>{
      for (final sound in [
        for (final row in _rows(db, StudioTable.sounds))
          ?_readRow(StudioTable.sounds, row, problems, StudioSound.ofRow),
      ])
        sound.hash: sound,
    };
    final clipRows = _rows(db, StudioTable.clips);
    final played = {
      for (final row in clipRows) row[ClipField.sound.columnName],
    };
    final clips = [
      for (final row in clipRows)
        ?_readRow(
          StudioTable.clips,
          row,
          problems,
          (row) => StudioClip.ofRow(row, sounds),
        ),
    ];
    final conflicts = [
      for (final row in _rows(db, StudioTable.conflicts))
        StudioConflict.ofRow(row),
    ];
    return _Read(
      StudioLayer(Overrides(settings), clips),
      sounds,
      [
        for (final sound in sounds.values)
          if (!played.contains(sound.hash)) sound,
      ],
      conflicts,
      problems,
    );
  }

  static T? _readRow<T>(
    StudioTable table,
    Map<String, Object?> row,
    List<StudioRowProblem> problems,
    T Function(Map<String, Object?> row) read,
  ) {
    try {
      return read(row);
    } on FormatException catch (error) {
      problems.add(
        StudioRowProblem(table.name, table.keyOf(row), error.message),
      );
      return null;
    }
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
    _state = _readIn(db);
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
  /// An edit that expects what the file holds ([RowEdit.were]) is written
  /// only where the file holds that, and skipped otherwise; an edit of some
  /// fields of a row writes them onto the row the file holds
  /// ([RowEdit.fields]). A clip writes its sound when the file has none of
  /// its hash; the audio of a new sound ([StudioChange.audio]) is copied
  /// into [folder], the talk's folder, as [StudioSound.file] when no file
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
        final made = change((layer: held.layer, sounds: held.sounds));
        _checkCells(made.cells);
        _copyAudio(made, folder, copied);
        applied = _applyIn(db, made);
      });
      return AppliedChange(
        layer: layer,
        undo: applied.undo,
        skipped: applied.skipped,
        rows: applied.rows,
      );
    } on Object {
      for (final file in copied) {
        if (file.existsSync()) file.deleteSync();
      }
      rethrow;
    }
  }

  static void _copyAudio(StudioChange change, String? folder, List<File> to) {
    for (final clip in change.clips.values.nonNulls) {
      final source = change.audio[clip.sound.hash];
      if (source == null) continue;
      if (folder == null) throw ArgumentError.notNull("folder");
      final target = File("$folder/${clip.sound.file}");
      if (target.existsSync()) continue;
      target.parent.createSync(recursive: true);
      File(source).copySync(target.path);
      to.add(target);
    }
  }

  /// Writes every edit of [change] into [db] by its table's description,
  /// one loop for every table.
  static _Applied _applyIn(Database db, StudioChange change) {
    final batch = _Batch(db);
    var rows = 0;
    final undo = <RowEdit>[];
    final skipped = <RowEdit>[];
    final written = <RowEdit>[];
    final undoSounds = <String, StudioSound>{};
    void remember(StudioTable table, Map<String, Object?>? row) {
      if (row == null || table.name != StudioTable.clips.name) return;
      if (batch.sound("${row[ClipField.sound.columnName]}") case final sound?) {
        undoSounds[sound.hash] = sound;
      }
    }

    for (final edit in change.edits) {
      final table = edit.table;
      if (!edit.isRow) {
        for (final held in batch.rowsUnder(table, edit.key)) {
          final key = table.keyOf(held);
          if (written.any((done) => done.writes(table, key))) continue;
          final readable = batch.readable(table, held);
          if (readable == null) continue;
          remember(table, readable);
          undo.add(RowEdit(table, key, readable, were: (row: null)));
        }
        rows += batch.remove(table, edit.key);
        written.add(edit);
        continue;
      }
      final held = batch.held(table, edit.key);
      if (!edit.expects(held)) {
        skipped.add(edit);
        continue;
      }
      final next = edit.onto(held);
      if (next != null && RowEdit.same(next, held)) {
        batch.resolve(table, edit.key, columns: edit.fields);
        continue;
      }
      if (next == null) {
        if (batch.referenced(table, edit.key)) {
          skipped.add(edit);
          continue;
        }
        final removed = batch.remove(table, edit.key);
        rows += removed;
        if (held == null || removed == 0) continue;
      } else {
        batch.bring(next, table, change.brings);
        rows += batch.put(table, next, columns: edit.fields);
      }
      remember(table, held);
      undo.add(
        RowEdit(
          table,
          edit.key,
          held,
          fields: held == null || next == null ? null : edit.fields,
          were: (row: held == null || next == null ? next : edit.partOf(next)),
        ),
      );
      written.add(edit);
    }
    final skippedConflicts = [
      for (final conflict in change.keptConflicts)
        if (!_deleteConflict(db, conflict)) conflict,
    ];
    return (
      undo: StudioChange.of(undo, brings: undoSounds),
      skipped: StudioChange.of(
        skipped,
        keptConflicts: skippedConflicts,
        brings: change.brings,
      ),
      rows: rows,
    );
  }

  static void _checkCells(Map<StudioCell, Object?> values) {
    for (final MapEntry(key: (:key, :setting), :value) in values.entries) {
      if (value == null) continue;
      setting.check(key);
      if (setting.value.plays(value)) continue;
      throw FormatException(
        "$value is no ${setting.value.name} for the ${setting.name} of $key",
      );
    }
  }

  /// Deletes the conflict on [on]; returns whether it was there.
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
    db.execute(
      "DELETE FROM conflicts WHERE ${keys.map((key) => "$key = ?").join(" AND ")}",
      [for (final key in keys) row[key]],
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
  const _Read(
    this.layer,
    this.sounds,
    this.unplayed,
    this.conflicts,
    this.problems,
  );

  static final none = _Read(
    StudioLayer.none,
    const {},
    const [],
    const [],
    const [],
  );

  final StudioLayer layer;
  final Map<String, StudioSound> sounds;
  final List<StudioSound> unplayed;
  final List<StudioConflict> conflicts;
  final List<StudioRowProblem> problems;

  static const _sounds = MapEquality<String, StudioSound>();
  static const _unplayed = ListEquality<StudioSound>();
  static const _conflicts = ListEquality<StudioConflict>();
  static const _problems = ListEquality<StudioRowProblem>();

  @override
  bool operator ==(Object other) =>
      other is _Read &&
      other.layer == layer &&
      _sounds.equals(other.sounds, sounds) &&
      _unplayed.equals(other.unplayed, unplayed) &&
      _conflicts.equals(other.conflicts, conflicts) &&
      _problems.equals(other.problems, problems);

  @override
  int get hashCode => Object.hash(
    layer,
    _sounds.hash(sounds),
    _unplayed.hash(unplayed),
    _conflicts.hash(conflicts),
    _problems.hash(problems),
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
  /// when none are named. Returns how many rows changed.
  ///
  /// Throws a [FormatException] when a column of [row] names a row of
  /// another table ([StudioColumn.references]) the file does not hold, such
  /// as a clip of a sound that is not there.
  int put(
    StudioTable table,
    Map<String, Object?> row, {
    Iterable<String>? columns,
  }) {
    for (final column in table.columns) {
      final target = switch (column.references) {
        final name? => StudioTable.called(name),
        null => null,
      };
      final named = row[column.columnName];
      if (target == null || named == null || holds(target, [named])) {
        continue;
      }
      throw FormatException(
        "The ${table.name} row ${table.keyOf(row).join(" ")} names the "
        "${column.word} $named, which the ${target.name} table does not hold",
      );
    }
    _db.execute(
      "INSERT OR REPLACE INTO ${table.name} (${row.keys.join(", ")}) "
      "VALUES (${List.filled(row.length, "?").join(", ")})",
      row.values.toList(),
    );
    final changed = _db.updatedRows;
    resolve(table, table.keyOf(row), columns: columns?.toSet());
    return changed;
  }

  /// Removes the rows of [table] whose key starts with [key], such as every
  /// setting of a key for a key without its setting, and every conflict on
  /// them. Returns how many rows it removed.
  int remove(StudioTable table, List<Object?> key) {
    final keys = table.keys.take(key.length);
    _db.execute(
      "DELETE FROM ${table.name} WHERE "
      "${keys.map((column) => "${column.columnName} = ?").join(" AND ")}",
      key,
    );
    final removed = _db.updatedRows;
    resolve(table, key);
    return removed;
  }

  /// Whether [table] holds the row of [key].
  bool holds(StudioTable table, List<Object?> key) => _db
      .select(
        "SELECT 1 FROM ${table.name} WHERE "
        "${table.keys.map((column) => "${column.columnName} = ?").join(" AND ")}",
        key,
      )
      .isNotEmpty;

  /// The rows of [table] whose key starts with [key], by column as the file
  /// stores them.
  List<Map<String, Object?>> rowsUnder(StudioTable table, List<Object?> key) {
    final keys = table.keys.take(key.length);
    return [
      for (final row in _db.select(
        "SELECT * FROM ${table.name} WHERE "
        "${keys.map((column) => "${column.columnName} = ?").join(" AND ")}",
        key,
      ))
        {for (final column in row.keys) column: row[column]},
    ];
  }

  /// The row of [key] in [table] as a deck reads it, by column as the file
  /// stores it, or null when there is none or it does not read.
  Map<String, Object?>? held(StudioTable table, List<Object?> key) =>
      switch (rowsUnder(table, key)) {
        [final row] => readable(table, row),
        _ => null,
      };

  /// [row] of [table] as a deck reads it, or null when it does not read,
  /// such as a clip whose sound is gone.
  Map<String, Object?>? readable(StudioTable table, Map<String, Object?> row) {
    try {
      if (table.name == StudioTable.sounds.name) {
        return StudioSound.ofRow(row).toRow();
      }
      if (table.name == StudioTable.clips.name) {
        final sound = this.sound("${row[ClipField.sound.columnName]}");
        if (sound == null) return null;
        return StudioClip.ofRow(row, {sound.hash: sound}).toRow();
      }
      return table.rowOf(table.valuesOf(row));
    } on FormatException {
      return null;
    }
  }

  /// The sound of [hash] the file holds, or null when it holds none that
  /// reads.
  StudioSound? sound(String hash) {
    final row = held(StudioTable.sounds, [hash]);
    return row == null ? null : StudioSound.ofRow(row);
  }

  /// Whether a row of another table, one that reads or not, names the row
  /// of [key] in [table] ([StudioColumn.references]), such as a clip that
  /// plays a sound.
  bool referenced(StudioTable table, List<Object?> key) {
    for (final other in StudioTable.all) {
      for (final column in other.columns) {
        if (column.references != table.name) continue;
        if (_db.select(
          "SELECT 1 FROM ${other.name} WHERE ${column.columnName} = ?",
          [key.first],
        ).isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  /// Puts the rows [row] of [table] names in another table
  /// ([StudioColumn.references]) where the file holds none, from [brings],
  /// the sounds a change brings by hash.
  void bring(
    Map<String, Object?> row,
    StudioTable table,
    Map<String, StudioSound> brings,
  ) {
    for (final column in table.columns) {
      if (column.references != StudioTable.sounds.name) continue;
      final hash = "${row[column.columnName]}";
      if (holds(StudioTable.sounds, [hash])) continue;
      if (brings[hash] case final sound?) {
        put(StudioTable.sounds, sound.toRow());
      }
    }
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
typedef _Applied = ({StudioChange undo, StudioChange skipped, int rows});

/// What a studio file holds as a change is worked out inside its write
/// ([StudioStore.update]): its [layer] and every sound it holds, by hash.
typedef StudioHeld = ({StudioLayer layer, Map<String, StudioSound> sounds});
