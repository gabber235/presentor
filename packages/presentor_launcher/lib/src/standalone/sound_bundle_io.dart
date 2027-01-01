import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_launcher/src/standalone/sound_bundle.dart";

/// The [SoundBundle] a folder of this computer holds.
extension SoundBundleFolder on Directory {
  /// The bundle in this folder, or null when there is none.
  ///
  /// Throws a [FormatException] for one this Presentor does not read.
  SoundBundle? readSoundBundle() {
    final file = File(p.join(path, SoundBundle.manifest));
    if (!file.existsSync()) return null;
    return SoundBundle.parse(file.readAsStringSync());
  }

  /// Writes what describes [bundle] into this folder, beside its files.
  void writeSoundBundle(SoundBundle bundle) =>
      File(p.join(path, SoundBundle.manifest))
        ..createSync(recursive: true)
        ..writeAsStringSync(bundle.description);

  /// The files of [bundle] that are not in this folder.
  List<String> missingOf(SoundBundle bundle) => [
    for (final file in bundle.files)
      if (!File(p.join(path, file)).existsSync()) file,
  ];
}
