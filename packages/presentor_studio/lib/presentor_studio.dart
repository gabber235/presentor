/// The studio file of a Presentor talk: a SQLite file of the settings a
/// deck plays with over its code, such as stage holds, beat lengths and
/// mark times, and the clips of audio that play with its keys, shared by
/// the app and the command line.
///
/// It needs SQLite through `dart:ffi`. What can be set and the overrides a
/// deck plays with are pure Dart in `package:presentor_timing`, which code
/// that also runs on the web imports instead.
library;

export "src/clip_field.dart";
export "src/studio_file_exception.dart";
export "src/studio_store.dart";
