import "dart:io";

import "package:presentor_studio/src/audio_probe.dart";
import "package:presentor_studio/src/studio_schema.dart";
import "package:presentor_studio/src/studio_store.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Measuring the sounds a studio file holds without a loudness or, in the
/// library, a hit, such as those imported before these were measured.
extension SoundMetering on AudioFolders {
  /// Measures every sound of the talk in the studio file [file], and of the
  /// sound library, whose loudness is not known, or whose hit is not and
  /// picks land by it (those of the library), and whose audio is there,
  /// and writes what it finds onto their rows. Nothing else of a row
  /// changes, and a file that is not there is not made. Gives how many it
  /// measured. A sound that cannot be read stays as it is.
  int meterSounds(String file) =>
      _meterIn(file, talk, StudioSchema.talk) +
      _meterIn("$library/${SoundLibrary.file}", library, StudioSchema.library);

  static int _meterIn(String file, String folder, StudioSchema schema) {
    if (!StudioStore.exists(file)) return 0;
    final missing = StudioStore.read(file, (store) {
      return [
        for (final sound in store.sounds.values)
          if (sound.loudness == null ||
              (schema == StudioSchema.library && sound.hit == null))
            sound,
      ];
    }, schema: schema);
    final edits = [for (final sound in missing) ?_metered(sound, folder)];
    if (edits.isEmpty) return 0;
    final store = StudioStore.create(file, schema: schema);
    try {
      return store.apply(StudioChange(edits)).count;
    } finally {
      store.close();
    }
  }

  static RowEdit? _metered(StudioSound sound, String folder) {
    final audio = File("$folder/${sound.file}");
    if (!audio.existsSync()) return null;
    try {
      final measured = audio.measured(name: sound.name);
      if (measured.loudness == null) return null;
      return RowEdit.patch(
        StudioTable.sounds,
        [sound.hash],
        {
          SoundField.loudness.columnName: measured.loudness,
          SoundField.peak.columnName: measured.peak,
          SoundField.hit.columnName: measured.hit?.inMilliseconds,
        },
      );
    } on FormatException {
      return null;
    }
  }
}
