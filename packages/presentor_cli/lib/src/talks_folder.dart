import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/workspace.dart";
import "package:presentor_timing/presentor_timing.dart";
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

  /// Reads the folder at [root]: the root package and every package of its
  /// [Workspace], leaving out what its workspace lists but is not there. For
  /// checks that must work in a folder that is not whole, and for the pinned
  /// packages of a recording.
  factory TalksFolder.read(String root) =>
      TalksFolder._of(root, Workspace.of(root));

  /// Finds the folder that holds [start], walking up to the pubspec that
  /// declares a `workspace`. Without [start] it starts from the
  /// `PRESENTOR_FOLDER` environment variable when set, so the command also
  /// works from outside the folder (with a sketch file in a scratch folder),
  /// and else from the current folder.
  ///
  /// Throws a [TalksFolderException] when the workspace lists a package that
  /// is not there, which pub refuses too.
  factory TalksFolder.find([Directory? start]) {
    final root = rootOf(start);
    final workspace = Workspace.of(root);
    if (workspace.missing.isEmpty) return TalksFolder._of(root, workspace);
    throw TalksFolderException(
      "$root/pubspec.yaml lists packages under workspace: that are not there: "
      "${workspace.missing.join(", ")}.\n"
      "Take them out of the list, or bring them back.",
    );
  }

  factory TalksFolder._of(String root, Workspace workspace) =>
      TalksFolder._classify(root, [
        for (final folder in [root, ...workspace.folders])
          WorkspacePackage(_nameOf(folder), folder),
      ]);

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

  /// Whether `presentor generate` writes the [TalkStyle.file] of [talk]. A talk
  /// without a style gets none, unless an earlier style left one that its deck
  /// may import.
  bool keepsStyleFile(Talk talk) =>
      hasStyle(talk) ||
      File(p.join(talk.package.path, TalkStyle.file)).existsSync();

  /// The packages called [names] and every package they depend on, however far
  /// down. What a package outside the workspace depends on is known once pub
  /// has resolved the folder ([isResolved]).
  Set<String> needed(Iterable<String> names) {
    final own = {for (final package in packages) package.name: package};
    final outside = _outside;
    final needed = <String>{};
    final open = [...names];
    while (open.isNotEmpty) {
      final name = open.removeLast();
      if (!needed.add(name)) continue;
      open.addAll(own[name]?.dependencies ?? outside[name] ?? const []);
    }
    return needed;
  }

  /// Whether pub has written down what every package depends on.
  bool get isResolved => _graph.existsSync();

  /// Whether pub resolved the folder after its packages last asked for others.
  bool get isUpToDate {
    final config = File(p.join(root, ".dart_tool", "package_config.json"));
    if (!isResolved || !config.existsSync()) return false;
    final resolved = config.lastModifiedSync();
    return [
      for (final folder in [root, for (final package in packages) package.path])
        for (final name in _askedIn) File(p.join(folder, name)),
    ].every(
      (file) =>
          !file.existsSync() || !file.lastModifiedSync().isAfter(resolved),
    );
  }

  /// The files that say which packages a folder needs.
  static const _askedIn = [
    "pubspec.yaml",
    "pubspec_overrides.yaml",
    "pubspec.lock",
  ];

  File get _graph => File(p.join(root, ".dart_tool", "package_graph.json"));

  /// What every resolved package depends on, as pub writes it down.
  Map<String, List<String>> get _outside {
    if (!isResolved) return const {};
    final graph = jsonDecode(_graph.readAsStringSync());
    if (graph case {"packages": final List<Object?> packages}) {
      return {
        for (final package in packages)
          if (package case {
            "name": final String name,
            "dependencies": final List<Object?> dependencies,
          })
            name: dependencies.cast<String>(),
      };
    }
    return const {};
  }

  /// The talk with [id], or `null`.
  Talk? talk(String id) {
    for (final talk in talks) {
      if (talk.id == id) return talk;
    }
    return null;
  }

  /// The talk with [id].
  ///
  /// Throws a [TalksFolderException] that lists the talks there are when no
  /// talk has it.
  Talk known(String id) =>
      talk(id) ??
      (throw TalksFolderException('Unknown talk "$id"; known: $talkIds'));

  /// The ids of the talks, for a message.
  String get talkIds => talks.map((talk) => talk.id).join(", ");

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
    final yaml = readYaml(p.join(folder, "pubspec.yaml"));
    return yaml is YamlMap ? "${yaml["name"]}" : p.basename(folder);
  }

  static String _workspaceRoot(Directory start) {
    var dir = start.absolute;
    String? nearest;
    while (true) {
      final pubspec = File(p.join(dir.path, "pubspec.yaml"));
      if (pubspec.existsSync()) {
        nearest ??= dir.path;
        final yaml = readYaml(pubspec.path);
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
    final yaml = readYaml(p.join(path, "pubspec.yaml"));
    if (yaml is! YamlMap) return const {};
    final section = yaml["presentor"];
    if (section is! YamlMap) return const {};
    return {
      for (final entry in section.entries) entry.key.toString(): entry.value,
    };
  }

  /// The names of the packages this one depends on.
  Set<String> get dependencies => _listed("dependencies");

  /// The names of the packages only its tests depend on.
  Set<String> get devDependencies => _listed("dev_dependencies");

  Set<String> _listed(String section) {
    final yaml = readYaml(p.join(path, "pubspec.yaml"));
    final dependencies = yaml is YamlMap ? yaml[section] : null;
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
  String get rehearsals => "${package.path}/${RehearsalHistory.file}";

  /// The sounds its pubspec names under `presentor: sounds:`, for those a
  /// play of the talk does not reach, such as one a live input starts.
  ///
  /// Throws a [TalksFolderException] when it is no list.
  List<String> get listedSounds => switch (package.settings["sounds"]) {
    null => const [],
    final List<Object?> names => [for (final name in names) "$name"],
    final other => throw TalksFolderException(
      "presentor: sounds: in ${package.path}/pubspec.yaml lists sounds by "
      "name, not $other.",
    ),
  };
}

/// Thrown when the talks folder or a talk in it cannot be found or read.
class TalksFolderException extends CommandException {
  /// Creates the exception with the [message] shown to the user.
  const TalksFolderException(super.message) : super.usage();
}

/// The YAML in the file at [path].
///
/// Throws a [TalksFolderException] that names the file, the line and what is
/// wrong with it when it does not parse.
Object? readYaml(String path) {
  final file = File(path);
  try {
    return loadYaml(file.readAsStringSync(), sourceUrl: file.uri);
  } on YamlException catch (error) {
    final line = (error.span?.start.line ?? 0) + 1;
    throw TalksFolderException(
      "$path does not parse, line $line: ${error.message}\n"
      "${error.span?.highlight() ?? ""}\n"
      "Fix the line and run the command again.",
    );
  }
}

/// The name of a talk as people read it.
extension InWords on String {
  /// This package name in words, such as `My Talk` for `my_talk`.
  String get inWords => split("_")
      .where((word) => word.isNotEmpty)
      .map((word) => word[0].toUpperCase() + word.substring(1))
      .join(" ");
}
