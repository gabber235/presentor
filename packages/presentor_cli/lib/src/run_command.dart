import "dart:io";

import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// `presentor run [talk] [flutter run flags]`: opens the launcher with every
/// talk, or straight into one talk.
Future<void> runRun(List<String> arguments) async {
  final folder = await TalksFolder.find();
  final (talk, flags) = _talkAndFlags(folder, arguments);
  if (exitCode != 0) return;
  final launcher = await generate(folder);
  if (launcher == null) return;

  final folders = [
    for (final talk in folder.talks) "${talk.id}=${talk.package.path}",
  ].join(",");
  exitCode = await _inherit("flutter", [
    "run",
    "--dart-define=TALK_DIRS=$folders",
    "--dart-define=TALKS_ROOT=${folder.root}",
    if (talk != null) "--dart-define=TALK=${talk.id}",
    ...flags,
  ], launcher.path);
}

/// `presentor build <talk> [platform] [flutter build flags]`: builds an app
/// that opens straight into one talk, to hand to someone or keep as a backup,
/// and copies it to `build/apps/<talk>/<platform>` named after the talk.
/// Without a talk it builds the launcher with every talk.
Future<void> runBuild(List<String> arguments) async {
  final folder = await TalksFolder.find();
  final (talk, rest) = _talkAndFlags(folder, arguments);
  if (exitCode != 0) return;
  final platform = rest.isNotEmpty && !rest.first.startsWith("-")
      ? rest.first
      : _hostPlatform();
  final flags = rest.isNotEmpty && !rest.first.startsWith("-")
      ? rest.skip(1)
      : rest;
  final launcher = await generate(folder);
  if (launcher == null) return;

  exitCode = await _inherit("flutter", [
    "build",
    platform,
    if (talk != null) "--dart-define=TALK=${talk.id}",
    ...flags,
  ], launcher.path);
  if (exitCode != 0) return;
  final name = talk?.id ?? launcher.name;
  final app = BuiltApp.of(
    platform: platform,
    launcher: launcher.name,
    launcherPath: launcher.path,
    root: folder.root,
    name: name,
    flags: flags,
  );
  if (app == null) {
    stdout.writeln("Built $name for $platform in ${launcher.path}/build.");
    return;
  }
  await app.copy();
  stdout.writeln("Built $name for $platform: ${app.app}");
}

/// `presentor talks`: every talk of the folder.
Future<void> runTalks(List<String> arguments) async {
  final folder = await TalksFolder.find();
  stdout.writeln("Talks in ${folder.root}:");
  for (final talk in folder.talks) {
    stdout.writeln("  ${talk.id.padRight(24)} ${talk.package.path}");
  }
  if (folder.launcher case final launcher?) {
    stdout.writeln("Launcher: ${launcher.name} (${launcher.path})");
  }
}

/// `presentor generate`: writes the launcher's list of talks.
Future<void> runGenerate(List<String> arguments) async {
  final folder = await TalksFolder.find();
  final launcher = await generate(folder);
  if (launcher != null) {
    stdout.writeln(
      "${folder.talks.length} talks in ${launcher.path}/$talksFile",
    );
  }
}

(Talk?, List<String>) _talkAndFlags(
  TalksFolder folder,
  List<String> arguments,
) {
  if (arguments.isEmpty || arguments.first.startsWith("-")) {
    return (null, arguments);
  }
  final talk = folder.talk(arguments.first);
  if (talk == null) {
    // A platform may stand where a talk can: presentor build macos.
    if (_platforms.contains(arguments.first)) return (null, arguments);
    stderr.writeln(
      'Unknown talk "${arguments.first}"; known: '
      "${folder.talks.map((talk) => talk.id).join(", ")}",
    );
    exitCode = 64;
    return (null, const []);
  }
  return (talk, arguments.sublist(1));
}

const _platforms = {"macos", "linux", "windows", "web", "apk", "ios"};

String _hostPlatform() => Platform.isMacOS
    ? "macos"
    : Platform.isWindows
    ? "windows"
    : "linux";

Future<int> _inherit(String executable, List<String> arguments, String dir) =>
    Process.start(
      executable,
      arguments,
      workingDirectory: dir,
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    ).then((process) => process.exitCode);
