import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_timing/host.dart";
import "package:sqlite3/sqlite3.dart";

/// Whether this program can open studio files.
///
/// `dart pub global activate`, which installed Presentor before 1.0, leaves
/// out the SQLite library that comes with a program. A compiled program, which
/// `dart install` makes, always has it.
bool get opensStudioFiles {
  // ignore: do_not_use_environment
  if (const bool.fromEnvironment("dart.vm.product")) return true;
  try {
    sqlite3.version;
    return true;
  } on ArgumentError {
    return false;
  }
}

/// Runs the `presentor` of `dart install` with [arguments] in place of this
/// program, and returns its exit code. So a `presentor` of
/// `dart pub global activate` that is still first on the path goes on to
/// work.
///
/// Throws a [CommandException] that says what to type when `dart install` did
/// not install one yet.
Future<int> runInstalled(List<String> arguments) async {
  final installed = HostProgram.installed("presentor");
  if (installed != null) return installed.runHere(arguments);
  throw const CommandException(
    "Presentor has a new way to install. Type this once, then run your "
    "command again: $cliUpdateCommand",
  );
}
