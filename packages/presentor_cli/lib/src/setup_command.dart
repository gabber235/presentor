import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// `presentor setup sync [--agent <name>]...`; see [setupUsage].
Future<void> runSetup(List<String> arguments) async {
  if (arguments.askForHelp) {
    stdout.write(setupUsage);
    return;
  }
  if (arguments.firstOrNull != "sync") {
    throw const CommandException.usage(setupUsage);
  }
  try {
    printSetupReport(
      syncSetup(
        TalksFolder.rootOf(),
        agents: parseAgentOptions(arguments.sublist(1)),
      ),
    );
  } on FormatException catch (error) {
    throw CommandException.usage(
      "${error.message}\n\npresentor setup help says how to call it.",
    );
  }
}
