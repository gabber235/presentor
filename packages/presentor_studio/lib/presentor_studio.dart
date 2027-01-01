/// The studio file of a Presentor talk: a SQLite file of the settings a
/// deck plays with over its code, such as stage holds, beat lengths and
/// mark times, and the sounds of the talk and the clips that place them on
/// its keys, shared by
/// the app and the command line.
///
/// It needs SQLite through `dart:ffi`. What can be set and the overrides a
/// deck plays with are pure Dart in `package:presentor_timing`, which code
/// that also runs on the web imports instead.
library;

export "src/audio_probe.dart";
export "src/first_picture_folder.dart";
export "src/shared_files.dart";
export "src/sound_metering.dart";
export "src/studio_backup.dart";
export "src/studio_file_exception.dart";
export "src/studio_history.dart";
export "src/studio_schema.dart";
export "src/studio_sound_files.dart";
export "src/studio_store.dart";
export "src/take_snapshot.dart" hide sourceStamp;
export "src/writer_lock.dart";
export "src/writer_wait.dart";
