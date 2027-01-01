import "dart:io";

import "package:presentor_timing/host.dart";

/// The text of the file at [path], or null when there is none.
///
/// Throws a [FileSystemException] when it is there but holds no readable text.
String? readSaved(String path) {
  final file = File(path);
  return file.existsSync() ? file.readAsStringSync() : null;
}

/// Puts [text] in the file at [path], all of it or nothing.
void replaceSaved(String path, String text) =>
    File(path).replaceWithString(text);

/// Renames the file at [path] to a free name beside it and returns that name,
/// or null when there is no file.
String? setAsideSaved(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  final kept = _reserveBeside(path);
  try {
    file.renameSync(kept.path);
  } on Object {
    kept.deleteSync();
    rethrow;
  }
  return kept.path;
}

/// An empty file with a name of its own, so that nothing else takes the name
/// before it is used.
File _reserveBeside(String path) {
  for (var number = 1; ; number++) {
    final free = File("$path.old${number == 1 ? "" : number}");
    if (FileSystemEntity.typeSync(free.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      continue;
    }
    try {
      return free..createSync(exclusive: true);
    } on PathExistsException {
      continue;
    }
  }
}
