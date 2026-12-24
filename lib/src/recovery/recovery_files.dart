/// The file access of the recovery. Unlike the settings of the user it throws
/// an [Exception] when a file is there but cannot be used, so that a damaged
/// file is never taken for a missing one. On the web nothing is kept.
library;

export "recovery_files_none.dart" if (dart.library.io) "recovery_files_io.dart";
