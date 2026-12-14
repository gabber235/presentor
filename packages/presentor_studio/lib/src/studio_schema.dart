import "package:meta/meta.dart";
import "package:presentor_studio/src/studio_store.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// What kind of studio file a SQLite file is, and the [tables] it holds,
/// each described once ([StudioTable]): a talk's `studio.db`, or the sound
/// library of a talks folder, `sounds/library.db`. Both follow the same
/// conventions: a [StudioStore] reads and writes them, with its journal in
/// memory, and git merges them by row with one driver. A file says which
/// it is by its [applicationId].
@immutable
class StudioSchema {
  const StudioSchema._(
    this.name,
    this.tables, {
    required this.version,
    required this.applicationId,
  });

  /// A talk's studio file: its settings, sounds, clips and conflicts.
  static const talk = StudioSchema._(
    "studio file",
    StudioTable.all,
    version: 4,
    applicationId: 0,
  );

  /// The sound library of a talks folder: its sounds, the groups of each
  /// sound kind and its conflicts.
  static const library = StudioSchema._(
    "sound library",
    StudioTable.library,
    version: 1,
    applicationId: 0x50534c42,
  );

  /// Every kind of studio file.
  static const values = [talk, library];

  /// The kind of studio file [db] is, by its application id: a talk's for
  /// one without an id, as every file before the library was.
  static StudioSchema of(Database db) {
    final id = db.select("PRAGMA application_id").first.values.first;
    return values.firstWhere(
      (schema) => schema.applicationId == id,
      orElse: () => talk,
    );
  }

  /// What people call a file of it, such as `sound library`.
  final String name;

  /// Its tables, in the order a file is made.
  final List<StudioTable> tables;

  /// The version of its schema this Presentor makes and reads.
  final int version;

  /// What `PRAGMA application_id` holds in a file of it.
  final int applicationId;

  /// The steps that bring a file of it from each version to the next.
  List<void Function(Database db)> get migrations =>
      this == talk ? StudioStore.migrations : _libraryMigrations;

  static final List<void Function(Database db)> _libraryMigrations = [
    (db) {
      for (final table in StudioTable.library) {
        db.execute(
          table.schema.replaceFirst(
            "CREATE TABLE ",
            "CREATE TABLE IF NOT EXISTS ",
          ),
        );
      }
    },
  ];

  @override
  String toString() => "StudioSchema($name)";
}
