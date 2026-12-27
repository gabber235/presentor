import "dart:io";

import "package:presentor_timing/host.dart";

/// The environment variables of the app's process.
Map<String, String> get hostEnvironment => Platform.environment;

/// The operating system the app runs on, as [Platform.operatingSystem]
/// names it.
String get hostOperatingSystem => Platform.operatingSystem;

/// The folder for temporary files, or `null` when there is none.
String? get temporaryFolder => Directory.systemTemp.path;

/// The text of the file at [path], or `null` when it cannot be read.
String? readTextSync(String path) {
  try {
    return File(path).readAsStringSync();
  } on FileSystemException {
    return null;
  }
}

/// Writes [text] to the file at [path], creating its folder; does nothing
/// when that fails.
///
/// The app stopping halfway leaves the file as it was, never half written.
void writeTextSync(String path, String text) {
  try {
    File(path).replaceWithString(text);
  } on FileSystemException {
    return;
  }
}

/// The text of the file at [path], or `null` when there is no such file.
Future<String?> readText(String path) async {
  final file = File(path);
  if (!file.existsSync()) return null;
  return file.readAsString();
}

/// Puts [text] in the file at [path], all of it or nothing.
Future<void> writeText(String path, String text) async =>
    File(path).replaceWithString(text);
