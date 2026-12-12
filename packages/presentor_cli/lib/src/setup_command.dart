import "dart:io";

import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// `presentor setup sync [--agent <name>]...`; see [setupUsage].
Future<void> runSetup(List<String> arguments) async {
  if (arguments.isEmpty || arguments.first != "sync") {
    final asked =
        arguments.isNotEmpty &&
        const {"help", "-h", "--help"}.contains(arguments.first);
    (asked ? stdout : stderr).write(setupUsage);
    if (!asked) exitCode = 64;
    return;
  }
  try {
    final report = syncSetup(
      TalksFolder.rootOf(),
      agents: parseAgentOptions(arguments.sublist(1)),
    );
    printSetupReport(report);
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln()
      ..write(setupUsage);
    exitCode = 64;
  }
}
