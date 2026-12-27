import "dart:io";

/// Runs a system file manager command.
typedef FileManagerRunner =
    Future<ProcessResult> Function(String, List<String>);

/// Reveals an exported file in its folder.
extension FileManager on File {
  /// Opens the folder and selects this file where supported.
  Future<void> reveal({
    required FileManagerRunner run,
    required String operatingSystem,
  }) async {
    final (command, arguments) = switch (operatingSystem) {
      "macos" => ("open", existsSync() ? ["-R", path] : [parent.path]),
      "windows" => (
        "explorer",
        existsSync() ? ["/select,$path"] : [parent.path],
      ),
      _ => ("xdg-open", [parent.path]),
    };
    final result = await run(command, arguments);
    if (result.exitCode == 0) return;
    if (operatingSystem == "windows" && result.exitCode == 1) return;
    throw ProcessException(
      command,
      arguments,
      "${result.stderr}",
      result.exitCode,
    );
  }
}

/// The system file manager's name on the reveal button.
extension FileManagerLabel on String {
  /// The action for this operating system.
  String get revealLabel => switch (this) {
    "macos" => "Show in Finder",
    "windows" => "Show in Explorer",
    _ => "Open folder",
  };
}
