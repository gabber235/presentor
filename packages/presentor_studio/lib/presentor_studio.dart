/// The studio data of a Presentor talk: a SQLite file of settings by key,
/// such as stage holds, beat lengths and mark times, shared by the app and
/// the command line.
///
/// It needs SQLite through `dart:ffi`. Code that also runs on the web
/// imports only `package:presentor_studio/studio_settings.dart`.
library;

export "src/studio_setting.dart";
export "src/studio_store.dart";
