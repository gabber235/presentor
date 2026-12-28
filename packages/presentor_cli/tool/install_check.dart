import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:yaml/yaml.dart";

import "local_registry.dart";

/// Installs the `presentor` of this checkout as a person does and works with
/// it, so what is published cannot differ from what was tested.
///
///     dart run tool/install_check.dart
///
/// It takes every package from a server on this computer, first with
/// `dart pub global activate`, as before 1.0, then with the command that one
/// says to type. Then it makes a talks folder, changes a talk in the studio
/// file and has git add and merge that file. Everything is made in a folder
/// that it removes. It needs Flutter and git on the path, and the network.
Future<void> main() async {
  final root = p.normalize(p.absolute("..", ".."));
  final temp = Directory.systemTemp.createTempSync("install_check");
  final registry = await LocalRegistry.start(
    _packagesOf(root),
    archives: Directory(p.join(temp.path, "archives"))..createSync(),
  );
  try {
    await _Person(temp.path, registry.url).install();
  } finally {
    await registry.close();
    temp.deleteSync(recursive: true);
  }
  stdout.writeln("Installed, and every step worked.");
}

/// The published packages of the repository at [root]: their folders by name.
Map<String, String> _packagesOf(String root) {
  final release =
      jsonDecode(
            File(p.join(root, "release-please-config.json")).readAsStringSync(),
          )
          as Map<String, Object?>;
  return {
    for (final folder in (release["packages"]! as Map).keys)
      _nameOf(p.join(root, "$folder")): p.normalize(p.join(root, "$folder")),
  };
}

String _nameOf(String folder) {
  final pubspec = loadYaml(
    File(p.join(folder, "pubspec.yaml")).readAsStringSync(),
  );
  return "${(pubspec as Map)["name"]}";
}

/// Someone with a computer of their own, below [home].
class _Person {
  _Person(this.home, String packages)
    : _environment = {
        "PUB_HOSTED_URL": packages,
        "PUB_CACHE": p.join(home, "pub"),
        "DART_DATA_HOME": p.join(home, "dart"),
        "PRESENTOR_NO_UPDATE_CHECK": "1",
        "GIT_CONFIG_GLOBAL": p.join(home, "gitconfig"),
      };

  final String home;
  final Map<String, String> _environment;

  /// Where pub puts programs, on the path of someone who used an earlier
  /// version.
  late final _pubBin = p.join(home, "pub", "bin");

  /// Where `dart install` puts them, on the path of someone who starts now.
  late final _dartBin = p.join(home, "dart", "install", "bin");

  /// The folder with programs that is on the path.
  late var _bin = _pubBin;

  /// Every step, each of which stops the check when it fails.
  Future<void> install() async {
    await _type("git config --global user.name Presenter");
    await _type("git config --global user.email presenter@example.com");
    await _type("git config --global init.defaultBranch main");

    await _type("dart pub global activate presentor_cli");
    final said = await _type("presentor --version", fails: true);
    final command = said.trim().split(": ").last;
    if (said.trim().contains("\n") || !command.startsWith("dart install ")) {
      throw StateError("The old install does not say what to type:\n$said");
    }
    await _type(command);
    await _type("presentor --version");

    _bin = _dartBin;
    await _type("presentor create talks --talk relay");
    final talks = p.join(home, "talks");
    await _type("git init", folder: talks);
    await _type("presentor setup sync", folder: talks);
    final stages = await _stagesOf("relay", talks);
    final (theirs, ours) = (stages.first, stages.last);
    await _hold(theirs, "2s", talks);
    await _type("git add .", folder: talks);
    await _type("git commit -q -m first", folder: talks);

    await _type("git switch -c other", folder: talks);
    await _hold(theirs, "3s", talks);
    await _type("git commit -a -m theirs", folder: talks);
    await _type("git switch main", folder: talks);
    await _hold(ours, "4s", talks);
    await _type("git commit -a -m ours", folder: talks);
    _bin = _pubBin;
    await _type("git merge other -m merged", folder: talks);

    final merged = await _type(
      "presentor studio textconv talks/relay/studio.db",
      folder: talks,
    );
    for (final (key, hold) in [(theirs, 3), (ours, 4)]) {
      final line = RegExp("$key.*\\b${hold * 1000}");
      if (line.hasMatch(merged)) continue;
      throw StateError("The merge lost the hold of $hold s of $key.");
    }
  }

  /// The keys of the stages of [talk] in play order, at least two.
  Future<List<String>> _stagesOf(String talk, String folder) async {
    final said = await _type(
      "presentor studio show $talk --json",
      folder: folder,
    );
    final timeline =
        jsonDecode(said.substring(said.indexOf("{"), said.lastIndexOf("}") + 1))
            as Map<String, Object?>;
    final stages = [
      for (final slide in (timeline["slides"]! as List).cast<Map>())
        for (final stage in (slide["stages"]! as List).cast<Map>())
          stage["key"]! as String,
    ];
    if (stages.toSet().length > 1) return stages;
    throw StateError("The new talk needs two stages to merge, not $stages.");
  }

  Future<void> _hold(String key, String time, String folder) =>
      _type("presentor studio set relay $key hold=$time", folder: folder);

  /// Types [command] in [folder] and returns what it said. Throws when it
  /// fails, or when it works though it should have failed ([fails]).
  Future<String> _type(
    String command, {
    String? folder,
    bool fails = false,
  }) async {
    stdout.writeln("> $command");
    final watch = Stopwatch()..start();
    final [program, ...words] = command.split(" ");
    final result = await Process.run(
      program,
      words,
      workingDirectory: folder ?? home,
      includeParentEnvironment: false,
      environment: {
        for (final MapEntry(:key, :value) in Platform.environment.entries)
          if (key.toUpperCase() != "PATH") key: value,
        ..._environment,
        "PATH": [
          _bin,
          Platform.environment["PATH"],
        ].join(Platform.isWindows ? ";" : ":"),
      },
      runInShell: true,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    final said = "${result.stdout}${result.stderr}";
    stdout.writeln("${said.trimRight()}\n  (${watch.elapsed.inSeconds} s)");
    if ((result.exitCode != 0) != fails) {
      throw StateError("$command gave ${result.exitCode}");
    }
    return said;
  }
}
