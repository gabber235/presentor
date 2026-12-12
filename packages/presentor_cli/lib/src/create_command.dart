import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/setup/agents.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";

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
on pub.dev (^0.1.0). Until those are published, pass one of the two.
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
Future<void> runCreate(List<String> arguments) async {
  if (arguments.isNotEmpty &&
      const {"help", "-h", "--help"}.contains(arguments.first)) {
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
  } on Object catch (error) {
    if (error is! FormatException && error is! ArgumentError) rethrow;
    stderr
      ..writeln(error is FormatException ? error.message : "$error")
      ..writeln()
      ..write(createUsage());
    exitCode = 64;
    return;
  }
  if (request.framework case PathFramework(
    :final root,
  ) when !File(p.join(root, "pubspec.yaml")).existsSync()) {
    stderr.writeln("No Presentor checkout at $root: it has no pubspec.yaml.");
    exitCode = 64;
    return;
  }

  final root = Directory(p.normalize(p.absolute(request.folder)));
  if (root.existsSync() && root.listSync().isNotEmpty) {
    stderr.writeln("${root.path} is not empty; pick a new folder.");
    exitCode = 64;
    return;
  }
  root.createSync(recursive: true);

  stdout.writeln("Making the launcher app with flutter create");
  if (!await runTool("flutter", [
    "create",
    "--no-pub",
    "--platforms",
    "linux,macos,windows,web",
    "--project-name",
    FolderTemplate.launcherFolder,
    "--description",
    "Runs every talk of this folder from one app.",
    FolderTemplate.launcherFolder,
  ], root.path)) {
    return;
  }
  for (final path in FolderTemplate.dropped) {
    final entity = Directory(p.join(root.path, path));
    if (entity.existsSync()) entity.deleteSync(recursive: true);
  }
  writeFiles(root.path, template.files);

  stdout.writeln("Getting packages with flutter pub get");
  if (!await runTool("flutter", ["pub", "get"], root.path)) return;

  final launcher = await generate(await TalksFolder.find(Directory(root.path)));
  if (launcher == null) return;

  syncRunnerFiles(root.path);
  final setup = syncSetup(
    root.path,
    agents: request.agents.isEmpty ? const ["all"] : request.agents,
  );
  stdout.writeln(
    "Skills for ${(setup.agents.toList()..sort()).join(", ")}, and AGENTS.md",
  );

  final shown = p.relative(root.path);
  stdout.writeln("""

Made ${root.path} with the talk ${request.talk}.

Next
  cd $shown
  presentor run ${request.talk}
""");
}

/// Writes [files], by their path below [root], making folders as needed.
void writeFiles(String root, Map<String, String> files) {
  for (final MapEntry(key: path, value: text) in files.entries) {
    File(p.join(root, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }
}
