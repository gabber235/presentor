import "dart:convert";
import "dart:io";

import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";

/// The studio sound a built app carries in its assets, under [asset]: the
/// audio its talks play while they are presented and what the player needs
/// to place it, so it plays with no studio file, sound library or talks
/// folder on the machine.
///
/// The audio lies as [AudioFolders] looks for it ([foldersOf]), with every
/// pitch shift, stretch and decoded file made ahead, so the app needs no
/// ffmpeg and never writes into itself.
@immutable
class SoundBundle {
  /// The sound of [talks], which play [files] and pick from [library].
  const SoundBundle({
    required this.talks,
    required this.library,
    required this.files,
  });

  /// The folder of the bundle among the assets of the app.
  static const asset = "presentor_sound";

  /// The file in the bundle that describes it.
  static const manifest = "sound.json";

  static const _version = 1;

  /// The ids of the talks that have sound.
  final Set<String> talks;

  /// The part of the sound library the talks pick from: the whole group of
  /// every kind they hit, since a pick is chosen from all of its group.
  final SoundLibrary library;

  /// Every audio file, relative to the bundle's folder.
  final List<String> files;

  /// Where the player finds the audio of the talk [id] in the bundle at
  /// [folder].
  static AudioFolders foldersOf(String folder, String id) => AudioFolders(
    talk: p.join(folder, "talks", id),
    library: p.join(folder, "library"),
  );

  /// The bundle in [folder], or null when there is none.
  ///
  /// Throws a [FormatException] for one this Presentor does not read.
  static SoundBundle? read(String folder) {
    final file = File(p.join(folder, manifest));
    if (!file.existsSync()) return null;
    final json = jsonDecode(file.readAsStringSync());
    if (json case {
      "version": _version,
      "talks": final List<Object?> talks,
      "files": final List<Object?> files,
      "sounds": final List<Object?> sounds,
      "groups": final Map<String, Object?> groups,
    }) {
      return SoundBundle(
        talks: {...talks.cast<String>()},
        files: files.cast<String>(),
        library: SoundLibrary(
          {
            for (final row in sounds.cast<Map<String, Object?>>())
              if (StudioSound.ofRow(row) case final sound) sound.hash: sound,
          },
          {
            for (final MapEntry(key: kind, value: hashes) in groups.entries)
              kind: (hashes! as List<Object?>).cast<String>(),
          },
        ),
      );
    }
    throw FormatException("${file.path} is no sound of this Presentor");
  }

  /// Writes what describes the bundle into [folder], beside its files.
  void write(String folder) => File(p.join(folder, manifest))
    ..createSync(recursive: true)
    ..writeAsStringSync(
      jsonEncode({
        "version": _version,
        "talks": talks.toList(),
        "files": files,
        "sounds": [for (final sound in library.sounds.values) sound.toRow()],
        "groups": {
          for (final MapEntry(key: kind, value: sounds)
              in library.groups.entries)
            kind: [for (final sound in sounds) sound.hash],
        },
      }),
    );

  /// The [files] that are not in [folder].
  List<String> missingIn(String folder) => [
    for (final file in files)
      if (!File(p.join(folder, file)).existsSync()) file,
  ];
}
