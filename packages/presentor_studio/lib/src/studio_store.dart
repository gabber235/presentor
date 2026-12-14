import "dart:async";
import "dart:io";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_setting.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its settings, writes them, and
/// notices when another process writes it or replaces it.
///
/// The file holds one table of settings, `settings (key, setting, value)`:
/// per key of a stage, beat or mark, each [StudioSetting] the studio gives
/// it in place of its code, such as `BaseComparisonSlide/decimaal`, `hold`,
/// `6000`. Its `conflicts (key, setting, base, ours, theirs)` table holds
/// what a git merge could not merge, until a write of that cell resolves
/// it.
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
  /// writing), [overrides] stays [Overrides.none] and the store looks again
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
  static const schemaVersion = 2;

  /// How long a connection waits for another writer before it fails.
  static const busyTimeout = Duration(seconds: 5);

  /// How long a write waits for a whole file at [path] when there is none,
  /// such as while git checks out another one, before it fails.
  static const replaceWait = Duration(seconds: 2);

  /// The table of settings, `(key, setting) -> value`.
  static const settingsTable = "settings";

  /// The table of the cells a git merge left in conflict,
  /// `(key, setting) -> base, ours, theirs`, each null where that side has
  /// no row.
  static const conflictsTable = "conflicts";

  /// The statements that bring a file from each version to the next: the
  /// first from 0 to 1, and so on. A new kind of setting needs no step,
  /// since every setting is a row of [settingsTable] ([StudioSetting]); a
  /// step only adds tables and columns, which the row merge of git takes
  /// from either side. Version 1, a table per kind of timing, never left a
  /// development checkout, so its step makes nothing.
  static const migrations = [
    <String>[],
    [
      "CREATE TABLE IF NOT EXISTS $settingsTable (key TEXT NOT NULL, "
          "setting TEXT NOT NULL, value NOT NULL, PRIMARY KEY (key, setting))",
      conflictsSchema,
    ],
  ];

  /// The statement that makes [conflictsTable] where it is missing, such as
  /// in a file of a merge that brings its first conflict.
  static const conflictsSchema =
      "CREATE TABLE IF NOT EXISTS $conflictsTable (key TEXT NOT NULL, "
      "setting TEXT NOT NULL, base, ours, theirs, PRIMARY KEY (key, setting))";

  /// The path of the file.
  final String path;

  Database? _db;
  FileIdentity? _identity;
  FileIdentity? _failed;
  int _dataVersion = 0;
  _Read _state = _Read.none;
  final _watchers = <Timer>{};

  /// Every setting in the file as last read, by key and setting. A row of
  /// a setting this Presentor does not know is left out.
  Map<StudioCell, Object> get settings => _state.settings;

  /// The [settings] as the overrides a deck plays with over its own.
  Overrides get overrides => _state.overrides;

  /// The cells a git merge left in conflict, as last read, by key.
  List<StudioConflict> get conflicts => _state.conflicts;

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
      final state = _readFrom(db);
      _db?.close();
      _db = db;
      _state = state;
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

  static _Read _readFrom(Database db) {
    final settings = <StudioCell, Object>{};
    for (final row in db.select(
      "SELECT key, setting, value FROM $settingsTable",
    )) {
      final setting = StudioSetting.named(row["setting"] as String);
      final value = row["value"];
      if (setting == null || value == null) continue;
      settings[(key: row["key"] as String, setting: setting)] = value;
    }
    final conflicts = [
      for (final row in db.select(
        "SELECT key, setting, base, ours, theirs FROM $conflictsTable "
        "ORDER BY key, setting",
      ))
        StudioConflict(
          key: row["key"] as String,
          setting: row["setting"] as String,
          base: row["base"],
          ours: row["ours"],
          theirs: row["theirs"],
        ),
    ];
    return _Read(settings, conflicts);
  }

  void _read() {
    final db = _db!;
    _identity = FileIdentity.of(path);
    _dataVersion = _versionOf(db);
    _state = _readFrom(db);
  }

  /// Writes [values] in one transaction: each cell to its value, or out of
  /// the file where the value is null, so it plays as its code again. A
  /// conflict a merge left on a cell is resolved by writing the cell.
  /// Returns how many rows changed.
  ///
  /// Throws a [FormatException] when a key cannot hold its setting
  /// ([StudioSetting.check]) or a value is not of its setting's kind, and
  /// writes nothing then.
  int write(Map<StudioCell, Object?> values) {
    for (final MapEntry(key: (:key, :setting), :value) in values.entries) {
      setting.check(key);
      if (value == null || setting.value.holds(value)) continue;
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
            [key, setting.name, value],
          );
        }
        changed += db.updatedRows;
        db.execute(
          "DELETE FROM $conflictsTable WHERE key = ? AND setting = ?",
          [key, setting.name],
        );
      }
      return changed;
    });
  }

  /// Removes every setting of each of [keys], and resolves their
  /// conflicts, in one transaction; returns how many settings it removed.
  int unset(Iterable<String> keys) => _write((db) {
    var removed = 0;
    for (final key in keys) {
      db.execute("DELETE FROM $settingsTable WHERE key = ?", [key]);
      removed += db.updatedRows;
      db.execute("DELETE FROM $conflictsTable WHERE key = ?", [key]);
    }
    return removed;
  });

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
    return _db ?? (throw StateError("No whole studio file is at $path."));
  }

  /// SQLITE_READONLY_DBMOVED: the file was renamed or deleted under the
  /// connection.
  static const _readonlyMoved = 1032;

  /// Looks once whether the file was written or replaced since it was last
  /// read, and reads it again if so; returns whether [overrides] or
  /// [conflicts] changed.
  ///
  /// While no whole file is at [path], such as halfway through a git
  /// checkout, it keeps what it read last and looks again next time. A file
  /// it cannot open, such as one of a newer schema, throws a [StateError]
  /// once; the store keeps what it read last and tries again when that file
  /// changes.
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
  /// default). A file the store cannot open, such as one of a newer schema,
  /// is reported as an error on the stream, which goes on.
  Stream<Overrides> changes({
    Duration every = const Duration(milliseconds: 16),
  }) {
    late StreamController<Overrides> controller;
    Timer? timer;
    var last = overrides;
    controller = StreamController<Overrides>(
      onListen: () {
        last = overrides;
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

/// A cell a git merge left in conflict: both sides changed the [setting]
/// of [key] differently. The file holds [ours] until a write of the cell
/// resolves it.
@immutable
class StudioConflict {
  /// Creates the conflict on [setting] of [key], with the [base], [ours]
  /// and [theirs] values, each null where that side has no row.
  const StudioConflict({
    required this.key,
    required this.setting,
    required this.base,
    required this.ours,
    required this.theirs,
  });

  /// The key, such as `BaseComparisonSlide/decimaal`.
  final String key;

  /// The setting's name, such as `hold` ([StudioSetting.named]).
  final String setting;

  /// The value in the merge base, or null without a row.
  final Object? base;

  /// Our value, which the file holds, or null without a row.
  final Object? ours;

  /// Their value, or null without a row.
  final Object? theirs;

  @override
  bool operator ==(Object other) =>
      other is StudioConflict &&
      other.key == key &&
      other.setting == setting &&
      other.base == base &&
      other.ours == ours &&
      other.theirs == theirs;

  @override
  int get hashCode => Object.hash(key, setting, base, ours, theirs);

  @override
  String toString() =>
      "StudioConflict($key $setting: base $base, ours $ours, theirs $theirs)";
}

/// What a store read last: the settings, their overrides and the
/// conflicts.
@immutable
class _Read {
  _Read(this.settings, this.conflicts)
    : overrides = StudioSetting.overridesOf(settings);

  static final none = _Read(const {}, const []);

  final Map<StudioCell, Object> settings;
  final Overrides overrides;
  final List<StudioConflict> conflicts;

  static const _conflicts = ListEquality<StudioConflict>();

  @override
  bool operator ==(Object other) =>
      other is _Read &&
      other.overrides == overrides &&
      _conflicts.equals(other.conflicts, conflicts);

  @override
  int get hashCode => Object.hash(overrides, _conflicts.hash(conflicts));
}
