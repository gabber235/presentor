import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talk_style.dart";
import "package:yaml/yaml.dart";

/// A folder of talks: a pub workspace whose packages include one launcher app
/// and any number of talks.
///
/// A package is a talk when its pubspec names its deck:
///
/// ```yaml
/// presentor:
///   deck: starlinkDeck
/// ```
///
/// where `starlinkDeck` is a top level `Deck` exported by the package's main
/// library, `package:<name>/<name>.dart`. The launcher is the package whose
/// pubspec says `presentor: {launcher: true}`. The root pubspec may hold
/// the folder's style under `presentor: style:`; see [TalkStyle].
class TalksFolder {
  TalksFolder._(this.root, this.talks, this.launcher, this.packages);

  /// Reads the folder at [root] from its pubspecs alone, without asking
  /// pub: the root package and every folder its `workspace` lists that has
  /// a pubspec. For checks that must work before `flutter pub get`.
  factory TalksFolder.read(String root) {
    final yaml = loadYaml(File("$root/pubspec.yaml").readAsStringSync());
    final listed = yaml is YamlMap && yaml["workspace"] is YamlList
        ? (yaml["workspace"] as YamlList).map((entry) => "$entry")
        : const <String>[];
    return TalksFolder._classify(root, [
      WorkspacePackage(_nameOf(root), root),
      for (final entry in listed)
        if (File(p.join(root, entry, "pubspec.yaml")).existsSync())
          WorkspacePackage(
            _nameOf(p.join(root, entry)),
            p.normalize(p.join(root, entry)),
          ),
    ]);
  }

  factory TalksFolder._classify(String root, List<WorkspacePackage> packages) {
    final talks = <Talk>[];
    WorkspacePackage? launcher;
    for (final package in packages) {
      final settings = package.settings;
      if (settings["launcher"] == true) {
        if (launcher != null) {
          throw TalksFolderException(
            "Two launchers: ${launcher.name} and ${package.name}; "
            "keep presentor: {launcher: true} in one pubspec.",
          );
        }
        launcher = package;
      }
      if (settings["deck"] case final String deck) {
        talks.add(Talk(package, deck));
      }
    }
    return TalksFolder._(root, talks, launcher, packages);
  }

  /// The root of the workspace.
  final String root;

  /// Every talk, in the order the workspace lists them.
  final List<Talk> talks;

  /// The launcher app's package, or `null` when the folder has none.
  final WorkspacePackage? launcher;

  /// Every package of the workspace, talks and launcher included.
  final List<WorkspacePackage> packages;

  /// The `style:` section of the root pubspec's `presentor:` section, or
  /// `null` without one.
  Object? get styleSection => WorkspacePackage("", root).settings["style"];

  /// The style of [talk]: the folder's, with the keys the talk sets.
  TalkStyle styleOf(Talk talk) => TalkStyle.plain
      .merge(styleSection, where: "$root/pubspec.yaml")
      .merge(
        talk.package.settings["style"],
        where: "${talk.package.path}/pubspec.yaml",
      );

  /// Whether the folder or [talk] says anything about style.
  bool hasStyle(Talk talk) =>
      styleSection != null || talk.package.settings["style"] != null;

  /// The talk with [id], or `null`.
  Talk? talk(String id) {
    for (final talk in talks) {
      if (talk.id == id) return talk;
    }
    return null;
  }

  /// Finds the folder that holds [start], walking up to the pubspec that
  /// declares a `workspace`. Without [start] it starts from the
  /// `PRESENTOR_FOLDER` environment variable when set, so the command also
  /// works from outside the folder (with a sketch file in a scratch folder),
  /// and else from the current folder.
  static Future<TalksFolder> find([Directory? start]) async {
    final root = rootOf(start);
    final dart = resolveDartExecutable();
    final result = await Process.run(
      dart.executable,
      ["pub", "workspace", "list", "--json"],
      workingDirectory: root,
      runInShell: dart.runInShell,
    );
    if (result.exitCode != 0) {
      throw TalksFolderException(
        "dart pub workspace list failed in $root:\n${result.stderr}",
      );
    }
    final listed =
        (jsonDecode(result.stdout as String) as Map)["packages"] as List;
    return TalksFolder._classify(root, [
      for (final entry in listed.cast<Map<String, Object?>>())
        WorkspacePackage(entry["name"]! as String, entry["path"]! as String),
    ]);
  }

  /// The root of the folder that holds [start]; see [find] for where it
  /// starts without one.
  static String rootOf([Directory? start]) => _workspaceRoot(
    start ??
        switch (Platform.environment["PRESENTOR_FOLDER"]) {
          final folder? when folder.isNotEmpty => Directory(folder),
          _ => Directory.current,
        },
  );

  static String _nameOf(String folder) {
    final yaml = loadYaml(File("$folder/pubspec.yaml").readAsStringSync());
    return yaml is YamlMap ? "${yaml["name"]}" : p.basename(folder);
  }

  static String _workspaceRoot(Directory start) {
    var dir = start.absolute;
    String? nearest;
    while (true) {
      final pubspec = File("${dir.path}/pubspec.yaml");
      if (pubspec.existsSync()) {
        nearest ??= dir.path;
        final yaml = loadYaml(pubspec.readAsStringSync());
        if (yaml is YamlMap && yaml["workspace"] != null) return dir.path;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    if (nearest != null) return nearest;
    throw TalksFolderException(
      "No talks folder here: no pubspec.yaml in ${start.absolute.path} "
      "or above it.",
    );
  }
}

/// A package of the workspace.
class WorkspacePackage {
  /// Creates a package named [name] whose folder is [path].
  WorkspacePackage(this.name, this.path);

  /// The package name from its pubspec.
  final String name;

  /// The package's folder, absolute.
  final String path;

  /// The `presentor:` section of the package's pubspec, empty without one.
  Map<String, Object?> get settings {
    final yaml = loadYaml(File("$path/pubspec.yaml").readAsStringSync());
    if (yaml is! YamlMap) return const {};
    final section = yaml["presentor"];
    if (section is! YamlMap) return const {};
    return {
      for (final entry in section.entries) entry.key.toString(): entry.value,
    };
  }

  /// The names of the packages this one depends on.
  Set<String> get dependencies {
    final yaml = loadYaml(File("$path/pubspec.yaml").readAsStringSync());
    final dependencies = yaml is YamlMap ? yaml["dependencies"] : null;
    return {
      if (dependencies is YamlMap)
        for (final key in dependencies.keys) key.toString(),
    };
  }
}

/// A talk: a package with a deck.
class Talk {
  /// Creates the talk whose [deck] lives in [package].
  Talk(this.package, this.deck);

  /// The package the talk lives in.
  final WorkspacePackage package;

  /// The name of the top level `Deck` its main library exports.
  final String deck;

  /// The id that picks this talk on the command line: its package name.
  String get id => package.name;

  /// The file its rehearsals are recorded in.
  String get rehearsals => "${package.path}/rehearsals.json";
}

/// Thrown when the talks folder or a talk in it cannot be found or read.
class TalksFolderException implements Exception {
  /// Creates the exception with the [message] shown to the user.
  TalksFolderException(this.message);

  /// What went wrong, in words for the person at the command line.
  final String message;

  @override
  String toString() => message;
}

/// Resolves the `dart` executable and whether Windows needs a shell for it.
///
/// On Windows, prefers a native `dart.exe` (including Flutter's bundled
/// `cache/dart-sdk/bin/dart.exe`) so [Process.run] avoids `cmd.exe` shell
/// interpolation, falling back to `dart` with `runInShell: true` only when no
/// native binary is found.
({String executable, bool runInShell}) resolveDartExecutable({
  bool? isWindows,
  String? resolvedExecutable,
  Map<String, String>? environment,
}) {
  final windows = isWindows ?? Platform.isWindows;
  if (!windows) return (executable: "dart", runInShell: false);
  final current = resolvedExecutable ?? Platform.resolvedExecutable;
  if (p.basename(current).toLowerCase() == "dart.exe" &&
      File(current).existsSync()) {
    return (executable: current, runInShell: false);
  }
  final env = environment ?? Platform.environment;
  final pathEnv = env["PATH"] ?? env["Path"] ?? "";
  for (final dir in pathEnv.split(";")) {
    if (dir.isEmpty) continue;
    final direct = File(p.join(dir, "dart.exe"));
    if (direct.existsSync()) {
      return (executable: direct.path, runInShell: false);
    }
    final bundled = File(p.join(dir, "cache", "dart-sdk", "bin", "dart.exe"));
    if (bundled.existsSync()) {
      return (executable: bundled.path, runInShell: false);
    }
  }
  return (executable: "dart", runInShell: true);
}
