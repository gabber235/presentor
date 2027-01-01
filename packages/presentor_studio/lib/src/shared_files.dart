import "dart:io";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_studio/src/writer_lock.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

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

  /// Puts a file that holds [bytes] at [path], in place of what is there, and
  /// gives their hash.
  ///
  /// Throws a [FileSystemException] when it cannot, also when another program
  /// goes on writing here for longer than [patience].
  String place(Uint8List bytes, String path) {
    final hash = _hashOf(bytes);
    final parent = Directory(p.dirname(path))..createSync(recursive: true);
    _alone(() {
      final kept = File(p.join(folder, hash));
      if (!kept.existsSync() || _hashOf(kept.readAsBytesSync()) != hash) {
        kept.replaceWithBytes(bytes);
      }
      if (FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        File(path).deleteSync();
      }
      try {
        Link(path).createSync(p.relative(kept.path, from: parent.path));
      } on FileSystemException {
        File(path).writeAsBytesSync(bytes, flush: true);
      }
    });
    return hash;
  }

  static String _hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

  /// Removes the files that nothing below [users] links to any more.
  ///
  /// Throws a [FileSystemException], and removes nothing, when it cannot tell
  /// what is used, such as while something below [users] is being removed.
  void sweep(String users) {
    final kept = Directory(folder);
    if (!kept.existsSync()) return;
    _alone(() {
      final used = {
        for (final entity in Directory(
          users,
        ).listSync(recursive: true, followLinks: false))
          if (entity is Link) p.basename(entity.targetSync()),
      };
      for (final file in kept.listSync(followLinks: false).whereType<File>()) {
        if (!used.contains(p.basename(file.path))) file.deleteSync();
      }
    });
  }

  /// How long a program waits for another one that writes here.
  static final patience = 1.minutes;

  /// Does [work] while no other program places or removes a file, so none is
  /// removed between the look at it and the link to it.
  void _alone(void Function() work) {
    Directory(p.dirname(folder)).createSync(recursive: true);
    final lock = WriterLock.tryTake("$folder.lock", wait: patience);
    if (lock == null) {
      throw FileSystemException("Another program is writing here", folder);
    }
    try {
      work();
    } finally {
      lock.release();
    }
  }
}
