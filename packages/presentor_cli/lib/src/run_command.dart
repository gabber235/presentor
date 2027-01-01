import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/standalone/app_picture.dart";
import "package:presentor_cli/src/standalone/standalone_app.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/web/web_build.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// `presentor run [talk] [flutter run flags]`: opens the launcher with every
/// talk, or straight into one talk.
Future<void> runRun(List<String> arguments) async {
  final folder = TalksFolder.find();
  final (talk, flags) = folder._talkAndRest(arguments);
  final launcher = await generate(folder);
  final given = flags.givenTo(talk, launcher.path);

  final code = await HostProgram.flutter().found(
    () => HostProgram.flutter().runHere([
      "run",
      ...launcherDefines(
        folder.talks,
        p.join(launcher.path, "build"),
        root: folder.root,
        firstPictures: folder.pictureStamps(
          talk == null ? folder.talks : [talk],
          given,
        ),
      ),
      ...given,
    ], folder: launcher.path),
  );
  if (code != 0) throw CommandException.reported(code);
}

/// `presentor build <talk> [platform] [flutter build flags]`: builds an app
/// that opens straight into one talk, to hand to someone or keep as a backup,
/// and copies it to `build/apps/<talk>/<platform>` named after the talk.
/// Without a talk it builds the launcher with every talk.
///
/// The app holds only the talks it opens, the studio sound they play live
/// ([StandaloneApp]) and the picture each opens its 3D with ([TalkPictures]),
/// which is made anew when it is missing or the talk has changed. Audio that is
/// missing stops the build, and so does a talk that changes while it is built,
/// as its picture would be of before.
///
/// For the web the copy is a folder to put on any host, in any folder there:
/// it holds only what a browser asks for and says which talk it is, also
/// where its link is shared. `--url <address>` gives the address it will
/// have, which such a link needs to show the picture of the first slide
/// ([WebBuild]).
Future<void> runBuild(List<String> arguments) async {
  final folder = TalksFolder.find();
  final (talk, rest) = folder._talkAndRest(arguments);
  final (platform, given) = _platformAndFlags(rest);
  final web = platform == BuildPlatform.web ? WebBuild.parse(given) : null;
  final launcher = await generate(folder);
  final flags = (web?.flutterFlags ?? given).givenTo(talk, launcher.path);
  final name = talk?.id ?? launcher.name;
  final talks = talk == null ? folder.talks : [talk];
  final standalone = StandaloneApp(
    folder,
    launcher,
    name: name,
    talks: talks,
    ownName: talk != null,
  );
  final flutter = HostProgram.flutter();
  await flutter.output(["pub", "get"], launcher.path);
  final stamps = folder.pictureStamps(talks, flags);
  final defines = launcherDefines(
    talks,
    p.join(standalone.path, "build"),
    firstPictures: stamps,
  );
  final pictures = await folder.gatherPictures(
    launcher,
    talks,
    stamps,
    flags: [...defines, ...flags.defines],
    opens: talk,
  );
  await standalone.prepare(platform, pictures: pictures);

  final page = web == null ? null : WebBuild.pageOf(launcher, talk);
  final code = await flutter.found(
    () => flutter.runHere([
      "build",
      platform.name,
      ...defines,
      ...flags,
    ], folder: standalone.path),
  );
  final described = await page;
  if (code != 0) throw CommandException.reported(code);
  final now = folder.pictureStamps(talks, flags);
  if (pictures.keys.any((id) => now[id] != stamps[id])) {
    throw CommandException(
      "The build stopped because $name changed. An opening picture may be out "
      "of date. Build again.",
    );
  }
  final app = BuiltApp.of(
    platform: platform,
    launcher: launcher.name,
    launcherPath: standalone.path,
    root: folder.root,
    name: name,
    flags: flags,
    product: standalone.product,
  );
  await app.copy();
  if (described != null) {
    web!.finish(app.app, app: standalone.path, page: described);
  }
  stdout.writeln("Built $name for ${platform.name}: ${app.app}");
}

/// The usage of `presentor talks`.
const talksUsage = """
presentor talks

Lists every talk of this folder with where it lives, and the launcher.
""";

/// `presentor talks`: every talk of the folder.
Future<void> runTalks(List<String> arguments) async {
  if (arguments.helpOr(talksUsage)) return;
  final folder = TalksFolder.find();
  stdout.writeln("Talks in ${folder.root}:");
  for (final talk in folder.talks) {
    stdout.writeln("  ${talk.id.padRight(24)} ${talk.package.path}");
  }
  if (folder.launcher case final launcher?) {
    stdout.writeln("Launcher: ${launcher.name} (${launcher.path})");
  }
}

/// The usage of `presentor generate`.
const generateUsage = """
presentor generate

Writes the launcher's list of talks and each talk's style, as run, build and
deck do before they start.
""";

/// `presentor generate`: writes the launcher's list of talks.
Future<void> runGenerate(List<String> arguments) async {
  if (arguments.helpOr(generateUsage)) return;
  final folder = TalksFolder.find();
  final launcher = await generate(folder);
  stdout.writeln(
    "${folder.talks.length} talks in ${p.join(launcher.path, talksFile)}",
  );
}

extension on TalksFolder {
  /// The talk [arguments] name first, if any, and the arguments after it.
  (Talk?, List<String>) _talkAndRest(List<String> arguments) {
    final first = arguments.firstOrNull;
    if (first == null || first.startsWith("-")) return (null, arguments);
    if (talk(first) case final talk?) return (talk, arguments.sublist(1));
    // A platform may stand where a talk can: presentor build macos.
    if (BuildPlatform.named(first) != null) return (null, arguments);
    return (known(first), const []);
  }
}

(BuildPlatform, List<String>) _platformAndFlags(List<String> rest) {
  final first = rest.firstOrNull;
  if (first == null || first.startsWith("-")) {
    return (BuildPlatform.ofThisComputer, rest);
  }
  final platform = BuildPlatform.named(first);
  if (platform != null) return (platform, rest.sublist(1));
  throw CommandException.usage(
    "presentor build makes no app for $first; it makes one for "
    "${BuildPlatform.values.map((platform) => platform.name).join(", ")}",
  );
}

/// The file in a build folder that carries what the launcher is told of
/// its talks ([launcherDefines]).
const launcherDefinesFile = "presentor_launcher.json";

/// Writes what the studio file of each of [talks] gives its deck into
/// [launcherDefinesFile] in the folder [build], as the `PRESENTOR_STUDIO`
/// define: per talk id, its studio layer as JSON ([StudioLayer.toJson]),
/// its settings, sounds and clips. With the [root] of the talks folder, for
/// a launcher that runs from it, it holds that too (`TALKS_ROOT`), and the
/// folder of each talk by id as JSON (`PRESENTOR_TALKS`). With
/// [firstPictures], what stands for the app of each talk with 3D by id, it
/// holds that as JSON too (`PRESENTOR_FIRST_PICTURES`). Returns the flag that
/// hands the file to `flutter run` or `flutter build`, or none when
/// there is nothing to tell.
///
/// Throws a [StudioFileException] when a talk's studio file cannot be
/// read, which the command line prints with how to fix it.
///
/// A built app and a web page play the layer from the define, since they
/// have no studio file to read; the launcher on a desktop reads each talk's
/// file itself, live. Nothing is written into a talk, so no copy of
/// the file can go stale.
List<String> launcherDefines(
  List<Talk> talks,
  String build, {
  String? root,
  Map<String, String> firstPictures = const {},
}) {
  final layers = {
    for (final talk in talks)
      if (talk.readStudio((store) => store.layer) case final layer
          when !layer.isEmpty)
        talk.id: layer.toJson(),
  };
  final defines = {
    if (layers.isNotEmpty) LauncherDefine.studio: jsonEncode(layers),
    if (firstPictures.isNotEmpty)
      LauncherDefine.firstPictures: jsonEncode(firstPictures),
    if (root != null) ...{
      LauncherDefine.root: root,
      LauncherDefine.talks: jsonEncode({
        for (final talk in talks) talk.id: talk.package.path,
      }),
    },
  };
  final file = File(p.join(build, launcherDefinesFile));
  if (defines.isEmpty) {
    if (file.existsSync()) file.deleteSync();
    return const [];
  }
  file.replaceWithString(jsonEncode(defines));
  return ["--dart-define-from-file=${file.path}"];
}
