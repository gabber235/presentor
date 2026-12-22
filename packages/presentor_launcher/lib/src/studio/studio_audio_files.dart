import "package:file_selector/file_selector.dart";

/// Asks for audio files in the system's dialog and gives their paths, none
/// when the presenter closes it: several, or one unless [many].
Future<List<String>> chooseAudioFiles({bool many = true}) async {
  const types = [
    XTypeGroup(
      label: "Audio",
      extensions: ["wav", "mp3", "ogg", "flac", "m4a", "aac", "opus", "aiff"],
    ),
  ];
  final files = many
      ? await openFiles(acceptedTypeGroups: types)
      : [?await openFile(acceptedTypeGroups: types)];
  return [for (final file in files) file.path];
}
