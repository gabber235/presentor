import "dart:convert";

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
/// ffmpeg and never writes into itself. In a web page it lies under the names
/// [forBrowsers] gives.
@immutable
class SoundBundle {
  /// The sound of [talks], which play [files] and pick from [library].
  const SoundBundle({
    required this.talks,
    required this.library,
    required this.files,
  });

  /// The bundle [text], its [manifest], describes.
  ///
  /// Throws a [FormatException] for one this Presentor does not read.
  factory SoundBundle.parse(String text) {
    if (jsonDecode(text) case {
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
    throw const FormatException("This is no sound of this Presentor");
  }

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

  /// What describes the bundle, as [SoundBundle.parse] reads it.
  String get description => jsonEncode({
    "version": _version,
    "talks": talks.toList(),
    "files": files,
    "sounds": [for (final sound in library.sounds.values) sound.toRow()],
    "groups": {
      for (final MapEntry(key: kind, value: sounds) in library.groups.entries)
        kind: [for (final sound in sounds) sound.hash],
    },
  });

  /// Where a page finds the audio a desktop app plays from [path]: an MP3,
  /// which every browser plays and which is small to fetch.
  static String forBrowsers(String path) =>
      p.extension(path) == ".mp3" ? path : "$path.mp3";
}
