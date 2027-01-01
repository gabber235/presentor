import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_timing/host.dart";

/// The Flutter SDK's programs as the commands run them.
extension SdkPrograms on HostProgram {
  /// Runs it with [arguments] in [folder] and returns what it printed.
  ///
  /// Throws a [CommandException] with what it said when it fails, or with how
  /// to install it when it is not there.
  Future<String> output(List<String> arguments, String folder) async {
    final result = await found(() => run(arguments, folder: folder));
    if (result.exitCode == 0) return "${result.stdout}";
    throw CommandException(
      [
        "$name ${arguments.join(" ")} failed in $folder:",
        for (final said in [result.stdout, result.stderr])
          if ("$said".trim() case final text when text.isNotEmpty) text,
      ].join("\n"),
    );
  }

  /// What [start], which starts this program, gives.
  ///
  /// Throws a [CommandException] when the program is not on the path.
  Future<T> found<T>(Future<T> Function() start) async {
    try {
      return await start();
    } on ProcessException {
      throw CommandException(
        "No $name command on the path. Check that $name --version works in "
        "this terminal; https://docs.flutter.dev/get-started/install and "
        "step 1 of $setupGuide say how to get there.",
      );
    }
  }
}

/// The guide that sets up a computer for Presentor.
const setupGuide = "https://github.com/gabber235/presentor/blob/main/SETUP.md";

/// [words] as one command line for a POSIX shell: each word that holds
/// anything but letters, digits and `_@%+=:,./-` in single quotes, so a
/// key with a space stays one word and a value such as `$(...)` is never
/// run.
String shellCommand(List<String> words) => [
  for (final word in words)
    if (word.isNotEmpty && _plainWord.hasMatch(word))
      word
    else
      "'${word.replaceAll("'", r"'\''")}'",
].join(" ");

final _plainWord = RegExp(r"^[A-Za-z0-9_@%+=:,./-]+$");
