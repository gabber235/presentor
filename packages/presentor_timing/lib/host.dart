/// What every Presentor package that runs on a computer does the same way:
/// putting a file in place whole ([ReplaceFile]), waiting for another program
/// that works with a file ([AloneWithFile]) and starting the programs of the
/// Flutter SDK without a shell ([HostProgram]). It needs `dart:io`,
/// so code that also runs on the web does not import it.
library;

export "src/host/file_lock.dart";
export "src/host/host_program.dart";
export "src/host/replace_file.dart";
