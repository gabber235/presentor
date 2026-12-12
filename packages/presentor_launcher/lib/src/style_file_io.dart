import "dart:io";

import "package:presentor_launcher/src/style_choice.dart";

/// Whether the launcher can write the folder style here: only where there
/// is a file system.
const canSaveFolderStyle = true;

/// Writes [choice] into the root pubspec of the talks folder at [folder]
/// and returns the path of that pubspec.
Future<String> saveFolderStyle(String folder, StyleChoice choice) async {
  final pubspec = File("$folder/pubspec.yaml");
  await pubspec.writeAsString(choice.writeInto(await pubspec.readAsString()));
  return pubspec.path;
}
