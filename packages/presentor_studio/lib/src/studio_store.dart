import "dart:async";

import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_key.dart";
import "package:presentor_studio/src/studio_times.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its timings, writes single rows, and
/// notices when another process writes it or replaces it.
///
/// The file is plain SQLite in rollback journal mode, never a write ahead
/// log, so the one file holds every committed row, as git needs it. Every
/// connection waits for another writer ([busyTimeout]) instead of failing.
///
/// Another process can write the file, such as an agent through the
/// `presentor studio` commands, or replace it, such as git switching
/// branches. [refresh] notices both: a write through SQLite's
/// `data_version`, a replaced file through its [FileIdentity], which an
/// open connection does not see since it keeps the old file open. Before
/// every write the store looks too, so a write never lands in a file git
/// already replaced. [changes] looks every frame.
class StudioStore {
  /// Opens the studio file at [path], making it when it is not there, and
  /// brings its schema to [schemaVersion].
  ///
  /// Throws a [StateError] for a file of a newer schema than this store
  /// knows.
  StudioStore.open(this.path) {
    _open();
  }

  /// The name of a talk's studio file, in the talk's folder.
  static const file = "studio.db";

  /// The version of the schema this store makes and reads.
  static const schemaVersion = 1;

  /// How long a connection waits for another writer before it fails.
  static const busyTimeout = Duration(seconds: 5);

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

  late Database _db;
  FileIdentity? _identity;
  int _dataVersion = 0;
  StudioTimes _times = StudioTimes.none;
  final _watchers = <Timer>{};

  /// The timings in the file as last read.
  StudioTimes get times => _times;

  void _open() {
    final db = sqlite3.open(path);
    try {
      db
        ..execute("PRAGMA busy_timeout = ${busyTimeout.inMilliseconds}")
        ..select("PRAGMA journal_mode = DELETE");
      _migrate(db);
    } on Object {
      db.close();
      rethrow;
    }
    _db = db;
    _read();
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

  void _read() {
    _identity = FileIdentity.of(path);
    _dataVersion = _db.select("PRAGMA data_version").first.values.first! as int;
    Map<String, Duration> rows(StudioKind kind) => {
      for (final row in _db.select("SELECT key, ms FROM ${kind.table}"))
        row["key"] as String: Duration(milliseconds: row["ms"] as int),
    };
    _times = StudioTimes(
      holds: rows(StudioKind.hold),
      beats: rows(StudioKind.beat),
      marks: rows(StudioKind.mark),
    );
  }

  /// The value of the pragma [name] on the open connection, such as
  /// `journal_mode`.
  Object? pragma(String name) =>
      _db.select("PRAGMA $name").firstOrNull?.values.first;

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
  /// first; one replaced between that look and the write is opened and
  /// written again, since SQLite refuses to write a moved file.
  int _write(String sql, List<Object?> parameters) {
    refresh();
    try {
      _db.execute(sql, parameters);
    } on SqliteException catch (error) {
      if (error.extendedResultCode != _readonlyMoved) rethrow;
      _reopen();
      _db.execute(sql, parameters);
    }
    final changed = _db.updatedRows;
    _read();
    return changed;
  }

  /// SQLITE_READONLY_DBMOVED: the file was renamed or deleted under the
  /// connection.
  static const _readonlyMoved = 1032;

  void _reopen() {
    _db.close();
    _open();
  }

  /// Looks once whether the file was written or replaced since it was last
  /// read, and reads it again if so; returns whether [times] changed.
  ///
  /// While no file is at [path], such as halfway through a git checkout,
  /// it keeps what it read last.
  bool refresh() {
    final before = _times;
    final identity = FileIdentity.of(path);
    if (identity == null) return false;
    if (identity != _identity) {
      _reopen();
    } else {
      final version = _db.select("PRAGMA data_version").first.values.first;
      if (version == _dataVersion) return false;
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
          refresh();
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
    _db.close();
  }
}
