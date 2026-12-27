import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_studio/src/studio_file_exception.dart";
import "package:presentor_studio/src/studio_store.dart";
import "package:presentor_studio/src/writer_wait.dart";
import "package:presentor_timing/host.dart";
import "package:sqlite3/sqlite3.dart";

/// The copy Studio keeps of a talk's studio file, for a file a crash or a
/// full disk left damaged: the only other copy is the last git commit,
/// which misses what changed since, or does not exist yet.
///
/// It is in the talk's `build` folder, which git ignores.
class StudioBackup {
  /// The backup of the studio file at [path].
  const StudioBackup(this.path);

  /// The path of the studio file it is a copy of.
  final String path;

  String get _folder => p.join(p.dirname(path), "build", "studio_backup");

  /// The copy.
  File get file => File(p.join(_folder, p.basename(path)));

  /// When the copy was made, or null while there is none.
  DateTime? get made => file.existsSync() ? file.lastModifiedSync() : null;

  /// Copies the studio file as it is now, in place of the copy before it.
  /// Without a whole studio file it does nothing. A copy that turns out to
  /// be damaged never takes the place of a good one.
  ///
  /// Throws a [FileSystemException] or a [SqliteException] when it cannot be
  /// written, and a [StudioFileException] for a damaged file.
  void keep() {
    if (!StudioStore.isWhole(path)) return;
    final copy = file.partBeside();
    try {
      final db = sqlite3.open(path, mode: OpenMode.readWrite);
      try {
        db
          ..waitForWriters(StudioStore.busyTimeout)
          ..execute("VACUUM INTO ?", [copy.path]);
      } finally {
        db.close();
      }
      StudioStore.checkSound(copy.path);
      copy.renameSync(file.path);
    } on Object {
      if (copy.existsSync()) copy.deleteSync();
      rethrow;
    }
  }

  /// Moves the studio file, which does not read, out of the way and puts the
  /// copy in its place; without a copy the talk then has no studio file, and
  /// its next edit makes a new one. Returns where the old file now is, or
  /// null when there was none.
  ///
  /// Windows moves no file that another program has open, such as a second
  /// Presentor. There the old file is copied out of the way instead, and the
  /// studio file is written over: with the copy, or else as a new one that
  /// holds nothing.
  ///
  /// Throws a [FileSystemException] when a file cannot be moved or copied.
  String? restore() {
    Directory(_folder).createSync(recursive: true);
    final old = File(path);
    String? aside;
    if (old.existsSync()) {
      aside = p.join(
        _folder,
        "set_aside_${DateTime.now().millisecondsSinceEpoch}_"
        "${p.basename(path)}",
      );
      try {
        old.renameSync(aside);
      } on PathAccessException {
        old
          ..copySync(aside)
          ..writeAsBytesSync(
            file.existsSync() ? file.readAsBytesSync() : _newFile(),
            flush: true,
          );
        return aside;
      }
    }
    if (file.existsSync()) file.copySync(path);
    return aside;
  }

  Uint8List _newFile() {
    final made = Directory(_folder).createTempSync("new_");
    try {
      final studio = p.join(made.path, p.basename(path));
      StudioStore.create(studio).close();
      return File(studio).readAsBytesSync();
    } finally {
      made.deleteSync(recursive: true);
    }
  }
}
