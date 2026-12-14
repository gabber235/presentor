import "dart:io";

/// Overwrites the second page of the SQLite file at [path] with noise,
/// keeping its header and length, as a save stopped halfway can.
void damageStudioFile(String path) {
  final file = File(path).openSync(mode: FileMode.append);
  try {
    final header = (file..setPositionSync(16)).readSync(2);
    final pageSize = header[0] << 8 | header[1];
    file
      ..setPositionSync(pageSize)
      ..writeFromSync(List.filled(pageSize, 0xA5));
  } finally {
    file.closeSync();
  }
}

/// The `dart` that runs `bin/presentor.dart` from a test: the running one
/// under `dart test`, and the one on the path under `flutter test`, whose
/// own executable is the Flutter test runner.
String get dartExecutable {
  final running = Platform.resolvedExecutable;
  final name = running.split(Platform.pathSeparator).last;
  return name == "dart" || name == "dart.exe" ? running : "dart";
}
