import "package:presentor_launcher/src/style_choice.dart";

/// Whether the launcher can write the folder style here: not on the web,
/// which has no folder to write into.
const canSaveFolderStyle = false;

/// Never called, since [canSaveFolderStyle] is false.
Future<String> saveFolderStyle(String folder, StyleChoice choice) =>
    throw UnsupportedError("The web has no talks folder to write into");
