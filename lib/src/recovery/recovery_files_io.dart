import "dart:io";

/// The text of the file at [path], or null when there is none.
///
/// Throws a [FileSystemException] when it is there but holds no readable text.
String? readSaved(String path) {
  final file = File(path);
  return file.existsSync() ? file.readAsStringSync() : null;
}

/// Puts [text] in the file at [path], all of it or nothing.
///
/// The text is flushed to a file beside it, which then takes its place.
void replaceSaved(String path, String text) {
  final part = File("$path.$pid.part");
  part.parent.createSync(recursive: true);
  try {
    part
      ..writeAsStringSync(text, flush: true)
      ..renameSync(path);
  } on FileSystemException {
    if (part.existsSync()) part.deleteSync();
    rethrow;
  }
}

/// Renames the file at [path] to a free name beside it and returns that name,
/// or null when there is no file.
String? setAsideSaved(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  var kept = "$path.old";
  for (var number = 2; File(kept).existsSync(); number++) {
    kept = "$path.old$number";
  }
  file.renameSync(kept);
  return kept;
}
