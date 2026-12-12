/// Reads and writes files of the computer the app runs on, where there is
/// one: on the web there is no file system, so nothing is read and writing
/// fails.
library;

export "files_none.dart" if (dart.library.io) "files_io.dart";
