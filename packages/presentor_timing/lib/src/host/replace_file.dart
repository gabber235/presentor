import "dart:io";

import "package:path/path.dart" as p;

int _serial = 0;

/// Puts a file in place whole.
extension ReplaceFile on File {
  /// Gives [write] a file of its own beside this one and moves it here once
  /// [write] is done, so a reader finds the old file or the new one, never a
  /// half written one. The two have the same extension. When [write] throws,
  /// this file stays as it was.
  void replaceWith(void Function(File part) write) {
    final part = partBeside();
    try {
      write(part);
      part.renameSync(path);
    } finally {
      if (part.existsSync()) part.deleteSync();
    }
  }

  /// Replaces this file with one that holds [text] ([replaceWith]), making
  /// its folder when needed.
  void replaceWithString(String text) =>
      replaceWith((part) => part.writeAsStringSync(text, flush: true));

  /// Replaces this file with one that holds [bytes] ([replaceWith]), making
  /// its folder when needed.
  void replaceWithBytes(List<int> bytes) =>
      replaceWith((part) => part.writeAsBytesSync(bytes, flush: true));

  /// A file in the same folder, which is made when needed, that no other
  /// process and no other call uses, to make this one in.
  File partBeside() {
    parent.createSync(recursive: true);
    final name = p.basenameWithoutExtension(path);
    return File(
      p.join(parent.path, ".$name.$pid-${_serial++}.part${p.extension(path)}"),
    );
  }
}
