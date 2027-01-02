// The `presentor` command line: make a talks folder, then run, check and
// build its talks.
// ignore_for_file: avoid_print

import "dart:io";

import "package:presentor_cli/src/add_command.dart";
import "package:presentor_cli/src/check/check_command.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/native_install.dart";
import "package:presentor_cli/src/run_command.dart";
import "package:presentor_cli/src/setup_command.dart";
import "package:presentor_cli/src/sounds/sounds_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/upgrade/update_check.dart";
import "package:presentor_cli/src/upgrade_command.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_studio/presentor_studio.dart";

final _commands = <String, (String, Future<void> Function(List<String>))>{
  "create": (
    "<folder> [--style sky|ocean|ember|graphite] [--background sky|paper] "
        "[--talk <name>] "
        "[--framework <path>]: a talks folder ready to present; "
        "presentor create help",
    runCreate,
  ),
  "add": ("<name>: another talk in this folder; presentor add help", runAdd),
  "run": ("[talk] [flutter run flags]: open the launcher, or one talk", runRun),
  for (final (command, run) in [
    (DeckCommand.list, runList),
    (DeckCommand.check, runCheck),
    (DeckCommand.shoot, runShoot),
    (DeckCommand.film, runFilm),
  ])
    command.name: (
      "${command.arguments} [options]: ${command.summary}; "
          "${command.typedName} help",
      run,
    ),
  "studio": (
    "<command> <talk> ...: set a talk's timings (holds, beats, marks) and its "
        "sounds, and git's merge driver; presentor studio help",
    runStudio,
  ),
  "sounds": (
    "<command> ...: the folder's sound library that sound kinds pick from; "
        "presentor sounds help",
    runSounds,
  ),
  "build": (
    "[talk] [platform|pdf] [flutter build flags]: an app for one talk with its "
        "studio sound, its handout as a PDF, or the launcher",
    runBuild,
  ),
  "generate": (
    "write the launcher's list of talks and each talk's style",
    runGenerate,
  ),
  "setup": (
    "sync [--agent <name>]: write the agent skills and AGENTS.md; "
        "presentor setup help",
    runSetup,
  ),
  "upgrade": (
    "[--check | --notes <version>]: bring the folder to the latest Presentor, then print notes "
        "for your agent; presentor upgrade help",
    runUpgrade,
  ),
};

/// Commands Presentor starts itself, which the help leaves out.
const _inner = {"app": runApp};

/// Commands that skip the daily update check: they ask pub.dev themselves,
/// run before a folder exists, or run for git many times over.
const _noUpdateCheck = {"create", "upgrade", "studio"};

String get _help => [
  "presentor <command> [arguments]",
  "",
  "Commands",
  for (final MapEntry(key: name, value: (summary, _)) in _commands.entries)
    "  ${name.padRight(11)} $summary",
].join("\n");

Future<void> main(List<String> arguments) async {
  if (isPubGlobalProgram) {
    try {
      exitCode = await runInstalled(arguments);
    } on CommandException catch (error) {
      stderr.writeln(error.message);
      exitCode = error.code;
    }
    return;
  }
  if (arguments.firstOrNull == "--version") {
    print(cliVersion);
    return;
  }
  if (arguments.isEmpty ||
      const {"help", "-h", "--help"}.contains(arguments.first)) {
    print("Presentor $cliVersion\n\n$_help");
    return;
  }
  final run = switch (arguments) {
    // TODO: remove once KeptApp starts the keeper with the word app.
    ["deck", KeptApp.command, ...] => runApp,
    [final name, ...] => _commands[name]?.$2 ?? _inner[name],
    _ => null,
  };
  if (run == null) {
    stderr.writeln('Unknown command "${arguments.first}".\n\n$_help');
    exitCode = 64;
    return;
  }
  final notice = _noUpdateCheck.contains(arguments.first)
      ? Future<String?>.value()
      : startUpdateCheck();
  try {
    await run(arguments.sublist(1));
  } on CommandException catch (error) {
    if (error.message.isNotEmpty) stderr.writeln(error.message);
    exitCode = error.code;
  } on StudioFileException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
  // The check never holds the command up: an answer that is not in by now
  // is dropped, and exit ends the request.
  final line = await notice.timeout(
    const Duration(milliseconds: 300),
    onTimeout: () => null,
  );
  if (line != null) stderr.writeln("\n$line");
  await Future.wait([stdout.flush(), stderr.flush()]);
  exit(exitCode);
}
