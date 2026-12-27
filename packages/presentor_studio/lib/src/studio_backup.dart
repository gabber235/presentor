import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/src/studio_file_exception.dart";
import "package:presentor_studio/src/studio_store.dart";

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
  /// Throws a [FileSystemException] when it cannot be written, a
  /// [StudioFileException] for a damaged file, and what
  /// [StudioStore.bytesOf] throws.
  void keep() {
    if (!StudioStore.isWhole(path)) return;
    final bytes = StudioStore.bytesOf(path);
    Directory(_folder).createSync(recursive: true);
    final copy = File("${file.path}.new")..writeAsBytesSync(bytes, flush: true);
    try {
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
      old.renameSync(aside);
    }
    if (file.existsSync()) file.copySync(path);
    return aside;
  }
}
