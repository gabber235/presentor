import "dart:io";

/// Why a command stopped, in words for the person at the command line, which
/// prints [message] and exits with [code].
class CommandException implements Exception {
  /// Stops a command that failed.
  const CommandException(this.message) : code = 1;

  /// Stops a command that was called in a way it cannot run.
  const CommandException.usage(this.message) : code = 64;

  /// Stops a command that said itself what went wrong, with [code].
  const CommandException.reported(this.code) : message = "";

  /// What went wrong and what to do about it, or nothing when the command
  /// said so already.
  final String message;

  /// The exit code of the command.
  final int code;

  @override
  String toString() => message;
}

/// The arguments of a command.
extension CommandArguments on List<String> {
  /// Whether they ask for help.
  bool get askForHelp =>
      firstOrNull == "help" ||
      takeWhile(
        (word) => word != "--",
      ).any((word) => word == "-h" || word == "--help");

  /// Prints [usage] and returns true when they ask for help. Throws a
  /// [CommandException] that names the first one not among [known], so a
  /// command never runs as if an argument had not been there.
  bool helpOr(String usage, {Set<String> known = const {}}) {
    if (askForHelp) {
      stdout.write(usage);
      return true;
    }
    final unknown = where((argument) => !known.contains(argument)).firstOrNull;
    if (unknown == null) return false;
    throw CommandException.usage('Unknown argument "$unknown".\n\n$usage');
  }
}
