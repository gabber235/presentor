import "dart:async";
import "dart:io";

import "package:collection/collection.dart";
import "package:meta/meta.dart";
import "package:presentor_studio/src/clip_field.dart";
import "package:presentor_studio/src/file_identity.dart";
import "package:presentor_studio/src/studio_file_exception.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// A talk's studio file, open: reads its settings, writes them, and
/// notices when another process writes it or replaces it.
///
/// The file holds one table of settings, `settings (key, setting, value)`:
/// the cells of the [Overrides] a deck plays with over its code, one row
/// per key and [StudioSetting], such as `Launch/liftoff`, `hold`, `6000`,
/// each value as its setting stores it ([StudioValue.store]). Its `clips`
/// table holds the clips of audio that play with a key ([StudioClip]), one
/// row per clip by its id. Its `conflicts (key, setting, base, ours,
/// theirs)` table holds what a git merge could not merge, until a write of
/// that cell resolves it: a setting by its key and name, a value of a clip
/// by its id and `clips.<column>` ([ClipField]).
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
  static const settingsTable = "settings";

  /// The table of clips, one row per [StudioClip] by its id.
  static const clipsTable = "clips";

  /// The table of the cells a git merge left in conflict,
  /// `(key, setting) -> base, ours, theirs`, each null where that side has
  /// no row.
  static const conflictsTable = "conflicts";

  /// The statements that bring a file from each version to the next: the
  /// first from 0 to 1, and so on. A new setting needs no step,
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
    [
      "CREATE TABLE IF NOT EXISTS $clipsTable (id TEXT NOT NULL PRIMARY KEY, "
          "track TEXT NOT NULL, file TEXT NOT NULL, key TEXT NOT NULL, "
          "offset_ms INTEGER NOT NULL DEFAULT 0, "
          "trim_in_ms INTEGER NOT NULL DEFAULT 0, trim_out_ms INTEGER, "
          "gain_db REAL NOT NULL DEFAULT 0, length_ms INTEGER NOT NULL)",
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
  StudioFileException? _error;
  int _dataVersion = 0;
  _Read _state = _Read.none;
  final _watchers = <Timer>{};

  /// What a deck plays with over its own overrides, as the file was last
  /// read: its [settings], with a hold for every stage that has a voice
  /// clip and no hold set ([VoiceHolds.withVoiceHolds]).
  Overrides get overrides => _state.overrides;

  /// Every setting in the file as last read. A row of a setting this
  /// Presentor does not know is left out.
  Overrides get settings => _state.settings;

  /// Every clip in the file as last read, by id. A row that reads as no
  /// clip, such as one a merge left marked, is left out.
  List<StudioClip> get clips => _state.clips;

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
      final value = setting?.value.load(row["value"]);
      if (setting == null || value == null) continue;
      settings[setting.on(row["key"] as String)] = value;
    }
    final clips = [
      if (_hasTable(db, clipsTable))
        for (final row in db.select("SELECT * FROM $clipsTable ORDER BY id"))
          ?_clipOf(row),
    ];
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
    return _Read(settings, clips, conflicts);
  }

  static bool _hasTable(Database db, String name) => db.select(
    "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
    [name],
  ).isNotEmpty;

  static StudioClip? _clipOf(Row row) {
    try {
      return clipOfRow(row);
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
        db.execute(
          "DELETE FROM $conflictsTable WHERE key = ? AND setting = ?",
          [key, setting.name],
        );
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
      db.execute("DELETE FROM $conflictsTable WHERE $where", arguments);
    }
    return removed;
  });

  /// Writes each of [clips] in one transaction, in place of the clip of its
  /// id, and resolves the conflicts a merge left on its [fields], or on
  /// every field when not given, and on the clip as a whole. Returns how
  /// many rows changed.
  int putClips(Iterable<StudioClip> clips, {Set<ClipField>? fields}) =>
      _write((db) {
        var changed = 0;
        final slots = List.filled(clipColumns.length, "?").join(", ");
        for (final clip in clips) {
          db.execute(
            "INSERT OR REPLACE INTO $clipsTable (${clipColumns.join(", ")}) "
            "VALUES ($slots)",
            rowOfClip(clip),
          );
          changed += db.updatedRows;
          final resolved = [
            clipsTable,
            for (final field in fields ?? ClipField.values.toSet())
              "$clipsTable.${field.column}",
          ];
          db.execute(
            "DELETE FROM $conflictsTable WHERE key = ? AND setting IN "
            "(${List.filled(resolved.length, "?").join(", ")})",
            [clip.id, ...resolved],
          );
        }
        return changed;
      });

  /// Removes the clips of [ids] and every conflict a merge left on them, in
  /// one transaction; returns how many it removed.
  int removeClips(Iterable<String> ids) => _write((db) {
    var removed = 0;
    for (final id in ids) {
      db.execute("DELETE FROM $clipsTable WHERE id = ?", [id]);
      removed += db.updatedRows;
      db.execute(
        "DELETE FROM $conflictsTable WHERE key = ? AND "
        "(setting = ? OR setting LIKE ?)",
        [id, clipsTable, "$clipsTable.%"],
      );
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

  /// The key, such as `Launch/liftoff`.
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

/// What a store read last: the settings, the clips, what a deck plays
/// with, and the conflicts.
@immutable
class _Read {
  _Read(Map<StudioCell, Object> settings, this.clips, this.conflicts)
    : settings = Overrides(settings) {
    overrides = this.settings.withVoiceHolds(clips);
  }

  static final none = _Read(const {}, const [], const []);

  final Overrides settings;
  late final Overrides overrides;
  final List<StudioClip> clips;
  final List<StudioConflict> conflicts;

  static const _clips = ListEquality<StudioClip>();
  static const _conflicts = ListEquality<StudioConflict>();

  @override
  bool operator ==(Object other) =>
      other is _Read &&
      other.settings == settings &&
      _clips.equals(other.clips, clips) &&
      _conflicts.equals(other.conflicts, conflicts);

  @override
  int get hashCode =>
      Object.hash(settings, _clips.hash(clips), _conflicts.hash(conflicts));
}
