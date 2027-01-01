import "dart:io";

import "package:presentor_launcher/src/style_choice.dart";
import "package:presentor_timing/host.dart";
import "package:yaml/yaml.dart";

/// Whether the launcher can write the folder style here: only where there
/// is a file system.
const canSaveFolderStyle = true;

/// Saves a style in the talk that overrides it, or in the shared pubspec
/// when [talk] inherits the folder style. Returns the path that changed.
Future<String> saveStyle(
  String folder,
  StyleChoice choice, {
  String? talk,
}) async {
  if (talk != null) {
    final local = File("$talk/pubspec.yaml");
    final source = await local.readAsString();
    final pubspec = loadYaml(source);
    if (pubspec is! YamlMap) {
      throw const FormatException("Invalid talk pubspec.");
    }
    final presentor = pubspec["presentor"];
    if (presentor != null && presentor is! YamlMap) {
      throw const FormatException("Invalid presentor section.");
    }
    final style = presentor?["style"];
    if (style != null && style is! YamlMap) {
      throw const FormatException("Invalid talk style.");
    }
    if (style is YamlMap && style.isNotEmpty) {
      local.replaceWithString(choice.writeInto(source));
      return local.path;
    }
  }
  final root = File("$folder/pubspec.yaml");
  root.replaceWithString(choice.writeInto(await root.readAsString()));
  return root.path;
}
