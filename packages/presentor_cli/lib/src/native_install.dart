import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_timing/host.dart";

/// Whether `dart pub global activate` installed this program, as it did
/// before Presentor 1.0.
///
/// Such a program comes without its SQLite library. Linux and Windows then
/// open no studio file at all, and macOS opens it with the SQLite of the
/// system, so whether a file opens does not tell.
bool get isPubGlobalProgram =>
    Platform.script.pathSegments.contains("global_packages");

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
