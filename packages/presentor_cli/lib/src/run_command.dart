import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/standalone/standalone_app.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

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
    ...studioDefines(folder.talks, p.join(launcher.path, "build")),
    ...flags,
  ], launcher.path);
}

/// `presentor build <talk> [platform] [flutter build flags]`: builds an app
/// that opens straight into one talk, to hand to someone or keep as a backup,
/// and copies it to `build/apps/<talk>/<platform>` named after the talk.
/// Without a talk it builds the launcher with every talk.
///
/// The app holds only the talks it opens and, on a desktop, the studio
/// sound they play live ([StandaloneApp]). Audio that is missing stops the
/// build.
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
  final name = talk?.id ?? launcher.name;
  final talks = talk == null ? folder.talks : [talk];
  final standalone = StandaloneApp(folder, launcher, name: name, talks: talks);
  if (!await runTool("flutter", ["pub", "get"], launcher.path)) return;
  if (!await standalone.prepare(platform)) return;

  exitCode = await _inherit("flutter", [
    "build",
    platform,
    if (talk != null) "--dart-define=TALK=${talk.id}",
    ...studioDefines(talks, p.join(standalone.path, "build")),
    ...flags,
  ], standalone.path);
  if (exitCode != 0) return;
  final app = BuiltApp.of(
    platform: platform,
    launcher: launcher.name,
    launcherPath: standalone.path,
    root: folder.root,
    name: name,
    flags: flags,
  );
  if (app == null) {
    stdout.writeln("Built $name for $platform in ${standalone.path}/build.");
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

/// The file in a build folder that carries the studio layer of every talk
/// into a build ([studioDefines]).
const studioDefinesFile = "presentor_studio.json";

/// Writes what the studio file of each of [talks] gives its deck into
/// [studioDefinesFile] in the folder [build], as the `PRESENTOR_STUDIO`
/// define: per talk id, its studio layer as JSON ([StudioLayer.toJson]),
/// its settings, sounds and clips. Returns the flag that hands the file to
/// `flutter run` or `flutter build`, or none when no talk has a setting or
/// a clip.
///
/// Throws a [StudioFileException] when a talk's studio file cannot be
/// read, which the command line prints with how to fix it.
///
/// A built app and a web page play the layer from the define, since they
/// have no studio file to read; the launcher on a desktop reads each talk's
/// file itself, live. Nothing is written into a talk, so no copy of
/// the file can go stale.
List<String> studioDefines(List<Talk> talks, String build) {
  final layers = {
    for (final talk in talks)
      if (talk.readStudio((store) => store.layer) case final layer
          when !layer.isEmpty)
        talk.id: layer.toJson(),
  };
  final file = File(p.join(build, studioDefinesFile));
  if (layers.isEmpty) {
    if (file.existsSync()) file.deleteSync();
    return const [];
  }
  file
    ..createSync(recursive: true)
    ..writeAsStringSync(jsonEncode({"PRESENTOR_STUDIO": jsonEncode(layers)}));
  return ["--dart-define-from-file=${file.path}"];
}
