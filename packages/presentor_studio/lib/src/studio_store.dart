import "dart:async";
import "dart:io";

import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_key.dart";
import "package:presentor_studio/src/studio_times.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its timings, writes single rows, and
/// notices when another process writes it or replaces it.
///
/// The file is plain SQLite with a rollback journal, never a write ahead
/// log, so the one file holds every committed row, as git needs it. The
/// journal of a write stays in memory, never in a file next to it, since
/// git may replace the file in the middle of a write. Every connection
/// waits for another writer ([busyTimeout]) instead of failing.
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
  /// writing), [times] stays [StudioTimes.none] and the store looks again
  /// on the next [refresh]. Throws a [StateError] for a file of another
  /// schema than [schemaVersion].
  StudioStore.open(this.path) {
    _connect();
  }

  /// Opens the studio file at [path] to write it, making it when no file is
  /// there and bringing an older schema to [schemaVersion]: what the first
  /// `presentor studio set` of a talk does. Only this makes or migrates a
  /// file; every later look at it, after another process replaced it, only
  /// reads.
  ///
  /// Throws a [StateError] for a file of a newer schema, and when a file is
  /// there that is not whole within [replaceWait], such as one git is
  /// writing.
  StudioStore.create(this.path) {
    if (FileIdentity.of(path) == null) {
      final db = sqlite3.open(path);
      try {
        _setUp(db);
        _migrate(db);
      } finally {
        db.close();
      }
    } else {
      _waitForWhole();
      final db = sqlite3.open(path, mode: OpenMode.readWrite);
      try {
        _setUp(db);
        _migrate(db);
      } finally {
        db.close();
      }
    }
    _connect();
  }

  /// The name of a talk's studio file, in the talk's folder.
  static const file = "studio.db";

  /// The version of the schema this store makes and reads.
  static const schemaVersion = 1;

  /// How long a connection waits for another writer before it fails.
  static const busyTimeout = Duration(seconds: 5);

  /// How long a write waits for a whole file at [path] when there is none,
  /// such as while git checks out another one, before it fails.
  static const replaceWait = Duration(seconds: 2);

  /// The statements that bring a file from each version to the next: the
  /// first from 0 to 1, and so on. A new kind of row is a new table in a
  /// new step; a step only adds tables and columns, which the row merge of
  /// git takes from either side.
  static const migrations = [
    [
      "CREATE TABLE IF NOT EXISTS holds "
          "(key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL)",
      "CREATE TABLE IF NOT EXISTS beats "
          "(key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL)",
      "CREATE TABLE IF NOT EXISTS marks "
          "(key TEXT PRIMARY KEY NOT NULL, ms INTEGER NOT NULL)",
    ],
  ];

  /// The path of the file.
  final String path;

  Database? _db;
  FileIdentity? _identity;
  FileIdentity? _failed;
  int _dataVersion = 0;
  StudioTimes _times = StudioTimes.none;
  final _watchers = <Timer>{};

  /// The timings in the file as last read.
  StudioTimes get times => _times;

  /// Waits for other writers, and keeps the rollback journal of a write in
  /// memory: a journal file on disk outlives a git checkout that replaces
  /// the file under it, and the next connection to the new file would play
  /// the old file's pages into it.
  static void _setUp(Database db) {
    db
      ..execute("PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}")
      ..select("PRAGMA journal_mode = MEMORY");
  }

  /// Opens the whole file at [path] read write, without making or
  /// migrating it, and reads it; keeps the open connection and what it read
  /// when there is no whole file, or when opening fails, which it throws.
  void _connect() {
    final identity = FileIdentity.of(path);
    if (identity == null || !isWhole(path)) return;
    final db = sqlite3.open(path, mode: OpenMode.readWrite);
    try {
      _setUp(db);
      final found = db.userVersion;
      if (found != schemaVersion) {
        throw StateError(
          found > schemaVersion
              ? "The studio file $path has schema $found, newer than "
                    "$schemaVersion, which this Presentor knows; upgrade "
                    "Presentor to open it."
              : "The studio file $path has schema $found, older than "
                    "$schemaVersion; run presentor studio set on it once to "
                    "bring it up to date.",
        );
      }
      final times = _readFrom(db);
      _db?.close();
      _db = db;
      _times = times;
      _identity = identity;
      _failed = null;
      _dataVersion = _versionOf(db);
    } on Object {
      db.close();
      _failed = identity;
      rethrow;
    }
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
        throw StateError(
          "No whole studio file is at $path (it is missing or another "
          "process, such as a git checkout, is writing it); nothing was "
          "written. Try again once it is back.",
        );
      }
      sleep(const Duration(milliseconds: 10));
    }
  }

  static void _migrate(Database db) {
    final found = db.userVersion;
    if (found > schemaVersion) {
      throw StateError(
        "The studio file has schema $found, newer than $schemaVersion, "
        "which this Presentor knows; upgrade Presentor to open it.",
      );
    }
    if (found == schemaVersion) return;
    db.execute("BEGIN IMMEDIATE");
    try {
      for (var version = db.userVersion; version < schemaVersion; version++) {
        migrations[version].forEach(db.execute);
      }
      db
        ..userVersion = schemaVersion
        ..execute("COMMIT");
    } on Object {
      db.execute("ROLLBACK");
      rethrow;
    }
  }

  static int _versionOf(Database db) =>
      db.select("PRAGMA data_version").first.values.first! as int;

  static StudioTimes _readFrom(Database db) {
    Map<String, Duration> rows(StudioKind kind) => {
      for (final row in db.select("SELECT key, ms FROM ${kind.table}"))
        row["key"] as String: Duration(milliseconds: row["ms"] as int),
    };
    return StudioTimes(
      holds: rows(StudioKind.hold),
      beats: rows(StudioKind.beat),
      marks: rows(StudioKind.mark),
    );
  }

  void _read() {
    final db = _db!;
    _identity = FileIdentity.of(path);
    _dataVersion = _versionOf(db);
    _times = _readFrom(db);
  }

  /// The value of the pragma [name] on the open connection, such as
  /// `journal_mode`.
  Object? pragma(String name) =>
      _db?.select("PRAGMA $name").firstOrNull?.values.first;

  /// Sets the timing of [kind] for [key] to [value].
  ///
  /// Throws a [FormatException] when [key] is not a key of [kind]
  /// ([StudioKey.check]), and an [ArgumentError] for a negative [value].
  void set(StudioKind kind, String key, Duration value) {
    StudioKey.check(key, kind);
    if (value.isNegative) {
      throw ArgumentError.value(value, "value", "must not be negative");
    }
    _write(
      "INSERT INTO ${kind.table} (key, ms) VALUES (?, ?) "
      "ON CONFLICT (key) DO UPDATE SET ms = excluded.ms",
      [key, value.inMilliseconds],
    );
  }

  /// Removes every timing of [key]; returns whether there was one.
  bool unset(String key) {
    var removed = 0;
    for (final kind in StudioKind.values) {
      removed += _write("DELETE FROM ${kind.table} WHERE key = ?", [key]);
    }
    return removed > 0;
  }

  /// Runs [sql] with [parameters] on the file as it is now, and returns how
  /// many rows it changed. A file replaced since the last look is opened
  /// first, and one being replaced is waited for ([replaceWait]); one
  /// replaced between that look and the write is opened and written again,
  /// since SQLite refuses to write a moved file. A write never makes a file.
  int _write(String sql, List<Object?> parameters) {
    for (var attempt = 0; ; attempt++) {
      final db = _current();
      try {
        db.execute(sql, parameters);
      } on SqliteException catch (error) {
        if (error.extendedResultCode != _readonlyMoved || attempt > 2) rethrow;
        continue;
      }
      final changed = db.updatedRows;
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
    return _db ?? (throw StateError("No whole studio file is at $path."));
  }

  /// SQLITE_READONLY_DBMOVED: the file was renamed or deleted under the
  /// connection.
  static const _readonlyMoved = 1032;

  /// Looks once whether the file was written or replaced since it was last
  /// read, and reads it again if so; returns whether [times] changed.
  ///
  /// While no whole file is at [path], such as halfway through a git
  /// checkout, it keeps what it read last and looks again next time. A file
  /// it cannot open, such as one of a newer schema, throws a [StateError]
  /// once; the store keeps what it read last and tries again when that file
  /// changes.
  bool refresh() {
    final before = _times;
    final identity = FileIdentity.of(path);
    if (identity == null || identity == _failed) return false;
    final db = _db;
    if (identity != _identity || db == null) {
      _connect();
    } else {
      if (_versionOf(db) == _dataVersion) return false;
      _read();
    }
    return _times != before;
  }

  /// The timings each time they change on disk, by this store or another
  /// process, looked at every [every] (about once a frame by default).
  Stream<StudioTimes> changes({
    Duration every = const Duration(milliseconds: 16),
  }) {
    late StreamController<StudioTimes> controller;
    Timer? timer;
    var last = _times;
    controller = StreamController<StudioTimes>(
      onListen: () {
        last = _times;
        timer = Timer.periodic(every, (_) {
          try {
            refresh();
          } on Object catch (error, stack) {
            controller.addError(error, stack);
            return;
          }
          if (_times == last) return;
          last = _times;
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
