import "dart:io";

import "package:presentor_cli/src/command_exception.dart";

/// What building the launcher needs of Linux that a Flutter setup does not
/// bring: libsecret, which keeps the studio's sound key in the system's
/// secure storage.
///
/// Returns how to install it when it is missing, or `null` when it is there,
/// on another system, or without `pkg-config` to tell, which `flutter doctor`
/// asks for by itself.
Future<String?> missingLinuxLibraries() async {
  if (!Platform.isLinux) return null;
  try {
    final result = await Process.run("pkg-config", ["--exists", "libsecret-1"]);
    if (result.exitCode == 0) return null;
  } on ProcessException {
    return null;
  }
  return "Install the development files of libsecret: "
      "sudo apt install libsecret-1-dev on Debian and Ubuntu, "
      "sudo dnf install libsecret-devel on Fedora.";
}

/// Throws a [CommandException] when Linux cannot build the launcher
/// ([missingLinuxLibraries]).
Future<void> checkLinuxLibraries() async {
  final fix = await missingLinuxLibraries();
  if (fix == null) return;
  throw CommandException(
    "The launcher cannot be built: libsecret is missing.\n$fix",
  );
}
