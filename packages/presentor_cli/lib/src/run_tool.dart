import "dart:io";

/// Runs [executable] with [arguments] in [dir]; on failure says what it
/// printed, sets [exitCode] and returns false.
Future<bool> runTool(
  String executable,
  List<String> arguments,
  String dir,
) async {
  final result = await Process.run(
    executable,
    arguments,
    workingDirectory: dir,
    runInShell: Platform.isWindows,
  );
  if (result.exitCode == 0) return true;
  stderr
    ..writeln("$executable ${arguments.join(" ")} failed in $dir:")
    ..writeln(result.stdout)
    ..writeln(result.stderr);
  exitCode = 1;
  return false;
}
