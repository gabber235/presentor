import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/setup/agents.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/runner_sync.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_timing/host.dart";

/// How to call `presentor create`.
String createUsage() =>
    """
presentor create <folder> [options]

Makes a talks folder that is ready to present: a pub workspace with a
launcher app and a first talk, then runs flutter pub get, presentor
generate and presentor setup sync (skills for coding agents and AGENTS.md).

Options
  --style <colors>          ${TalkStyle.presets.join(", ")} (default sky)
  --background <page>       ${TalkStyle.backgrounds.join(", ")} (default sky)
  --talk <name>             the first talk's package name (default my_talk)
  --framework <path>        depend on a Presentor checkout on this computer
  --framework-git <url>[#ref]
                            depend on a Presentor git repository
  --agent <names>           claude, codex, gemini, cursor or all, comma
                            separated: the coding agents to write skills
                            for (default all)

Without --framework or --framework-git the folder depends on the versions
on pub.dev (${const HostedFramework().version}).
""";

/// The command line of `presentor create`, read.
class CreateRequest {
  /// Creates a request for [folder].
  const CreateRequest({
    required this.folder,
    required this.framework,
    this.colors = "sky",
    this.background = "sky",
    this.talk = "my_talk",
    this.agents = const [],
  });

  /// Reads the arguments after `create`. Throws a [FormatException] that
  /// says what is wrong.
  factory CreateRequest.parse(List<String> arguments) {
    String? folder;
    final options = <String, String>{};
    const known = {
      "--style",
      "--background",
      "--talk",
      "--framework",
      "--framework-git",
      "--agent",
    };
    for (var i = 0; i < arguments.length; i++) {
      final argument = arguments[i];
      if (!argument.startsWith("--")) {
        if (folder != null) {
          throw FormatException('One folder only; "$argument" is a second.');
        }
        folder = argument;
        continue;
      }
      final equals = argument.indexOf("=");
      final name = equals < 0 ? argument : argument.substring(0, equals);
      if (!known.contains(name)) {
        throw FormatException('Unknown option "$name".');
      }
      if (equals >= 0) {
        options[name] = argument.substring(equals + 1);
      } else if (i + 1 < arguments.length) {
        options[name] = arguments[++i];
      } else {
        throw FormatException("$name needs a value.");
      }
    }
    if (folder == null) throw const FormatException("Name the folder.");
    if (options.containsKey("--framework") &&
        options.containsKey("--framework-git")) {
      throw const FormatException(
        "Pass --framework or --framework-git, not both.",
      );
    }
    final colors = options["--style"] ?? "sky";
    if (!TalkStyle.presets.contains(colors)) {
      throw FormatException(
        'Unknown style "$colors"; pick one of '
        "${TalkStyle.presets.join(", ")}.",
      );
    }
    final background = options["--background"] ?? "sky";
    if (!TalkStyle.backgrounds.contains(background)) {
      throw FormatException(
        'Unknown background "$background"; pick one of '
        "${TalkStyle.backgrounds.join(", ")}.",
      );
    }
    final talk = options["--talk"] ?? "my_talk";
    if (!FolderTemplate.isPackageName(talk)) {
      throw FormatException(
        'The talk name "$talk" must be a Dart package name: lower case '
        "letters, digits and underscores, starting with a letter.",
      );
    }
    final agents = [?options["--agent"]];
    // Checked here so a wrong name fails before anything is made.
    if (agents.isNotEmpty) pickAgents("", requested: agents);
    return CreateRequest(
      folder: folder,
      agents: agents,
      colors: colors,
      background: background,
      talk: talk,
      framework: switch ((options["--framework"], options["--framework-git"])) {
        (final path?, _) => PathFramework(path),
        (_, final git?) => GitFramework.parse(git),
        _ => const HostedFramework(),
      },
    );
  }

  /// The folder to make, as given.
  final String folder;

  /// The colour preset of the folder.
  final String colors;

  /// The page background of the folder.
  final String background;

  /// The package name of the first talk.
  final String talk;

  /// Where the Presentor packages come from.
  final FrameworkSource framework;

  /// The coding agents to write skills for, as `--agent` gave them; empty
  /// for every agent.
  final List<String> agents;
}

/// `presentor create <folder> [options]`: makes a talks folder that is ready
/// to present. See [createUsage].
///
/// Throws a [CommandException] when it cannot; what it had made by then is
/// gone again, so the same command can run once more.
Future<void> runCreate(List<String> arguments) async {
  if (arguments.askForHelp) {
    stdout.write(createUsage());
    return;
  }
  final CreateRequest request;
  final FolderTemplate template;
  try {
    request = CreateRequest.parse(arguments);
    template = FolderTemplate(
      talk: request.talk,
      colors: request.colors,
      background: request.background,
      framework: request.framework,
    );
  } on FormatException catch (error) {
    throw CommandException.usage("${error.message}\n\n${createUsage()}");
  } on ArgumentError catch (error) {
    throw CommandException.usage("$error\n\n${createUsage()}");
  }
  if (request.framework case PathFramework(
    :final root,
  ) when !File(p.join(root, "pubspec.yaml")).existsSync()) {
    throw CommandException.usage(
      "No Presentor checkout at $root: it has no pubspec.yaml.",
    );
  }
  final root = Directory(p.normalize(p.absolute(request.folder)));
  _checkFree(root);
  await HostProgram.flutter().output(["--version"], Directory.current.path);

  final existed = root.existsSync();
  root.createSync(recursive: true);
  try {
    await _make(root.path, request, template);
  } on Object {
    if (existed) {
      for (final entity in root.listSync()) {
        entity.deleteSync(recursive: true);
      }
    } else {
      root.deleteSync(recursive: true);
    }
    stderr.writeln("Nothing was kept in ${root.path}; run create again.\n");
    rethrow;
  }

  final shown = p.relative(root.path);
  stdout.writeln("""

Made ${root.path} with the talk ${request.talk}.

Next
  cd ${Platform.isWindows ? '"$shown"' : shellCommand([shown])}
  presentor run ${request.talk}
""");
}

/// Throws a [CommandException] when a talks folder cannot be made at [root].
void _checkFree(Directory root) {
  final type = FileSystemEntity.typeSync(root.path);
  if (type == FileSystemEntityType.notFound) return;
  if (type != FileSystemEntityType.directory) {
    throw CommandException.usage(
      "${root.path} is a file; pick a new or an empty folder.",
    );
  }
  if (root.listSync().isEmpty) return;
  final halfMade =
      Directory(
        p.join(root.path, FolderTemplate.launcherFolder),
      ).existsSync() &&
      !ManagedState.existsIn(root.path);
  throw CommandException.usage(
    halfMade
        ? "${root.path} holds a talks folder that is not finished, such as "
              "one an earlier create was stopped in. Remove it and run this "
              "again, or finish it: run flutter pub get, presentor generate "
              "and presentor upgrade in it."
        : "${root.path} is not empty; pick a new folder.",
  );
}

Future<void> _make(
  String root,
  CreateRequest request,
  FolderTemplate template,
) async {
  stdout.writeln("Making the launcher app with flutter create");
  await HostProgram.flutter().output([
    "create",
    "--no-pub",
    "--platforms",
    "linux,macos,windows,web",
    "--project-name",
    FolderTemplate.launcherFolder,
    "--description",
    "Runs every talk of this folder from one app.",
    FolderTemplate.launcherFolder,
  ], root);
  for (final path in FolderTemplate.dropped) {
    final entity = Directory(p.join(root, path));
    if (entity.existsSync()) entity.deleteSync(recursive: true);
  }
  writeFiles(root, template.files);

  stdout.writeln("Getting packages with flutter pub get");
  await HostProgram.flutter().output(["pub", "get"], root);
  await generate(TalksFolder.find(Directory(root)));

  syncRunnerFiles(TalksFolder.find(Directory(root)));
  final setup = syncSetup(
    root,
    agents: request.agents.isEmpty ? const ["all"] : request.agents,
  );
  ManagedState.read(root)
    ..migrated = cliVersion
    ..write(root);
  stdout.writeln(
    "Skills for ${(setup.agents.toList()..sort()).join(", ")}, and AGENTS.md",
  );
}

/// Writes [files], by their path below [root], making folders as needed.
void writeFiles(String root, Map<String, String> files) {
  for (final MapEntry(key: path, value: text) in files.entries) {
    File(p.join(root, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
}
