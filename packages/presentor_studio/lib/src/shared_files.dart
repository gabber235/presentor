import "dart:io";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;

/// Files kept once in [folder], each named after the hash of what is in it,
/// and linked to from every place that needs one. So ten recordings of a talk
/// hold its pictures once.
///
/// Where the system makes no links, as on Windows without developer mode, a
/// place gets a copy of its own.
class SharedFiles {
  /// Keeps files in [folder], made once the first is placed.
  const SharedFiles(this.folder);

  /// Where the files are.
  final String folder;

  /// Puts a file that holds [bytes] at [path] and gives their hash.
  String place(Uint8List bytes, String path) {
    final hash = _hashOf(bytes);
    final kept = File(p.join(folder, hash));
    if (!kept.existsSync() || _hashOf(kept.readAsBytesSync()) != hash) {
      kept.parent.createSync(recursive: true);
      File("${kept.path}.new")
        ..writeAsBytesSync(bytes, flush: true)
        ..renameSync(kept.path);
    }
    final parent = Directory(p.dirname(path))..createSync(recursive: true);
    try {
      Link(path).createSync(p.relative(kept.path, from: parent.path));
    } on FileSystemException {
      File(path).writeAsBytesSync(bytes, flush: true);
    }
    return hash;
  }

  static String _hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

  /// Removes the files that nothing below [users] links to any more. One that
  /// is younger than [settled] stays, as what needs it may still be made.
  void sweep(String users, {Duration settled = const Duration(hours: 1)}) {
    final kept = Directory(folder);
    if (!kept.existsSync()) return;
    final used = {
      for (final entity in Directory(
        users,
      ).listSync(recursive: true, followLinks: false))
        if (entity is Link) p.basename(entity.targetSync()),
    };
    final before = DateTime.now().subtract(settled);
    for (final file in kept.listSync(followLinks: false).whereType<File>()) {
      if (used.contains(p.basename(file.path))) continue;
      if (file.lastModifiedSync().isAfter(before)) continue;
      file.deleteSync();
    }
  }
}
