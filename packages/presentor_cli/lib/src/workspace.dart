import "dart:io";

import "package:glob/glob.dart";
import "package:glob/list_local_fs.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:yaml/yaml.dart";

/// The packages of a pub workspace, read from its pubspecs alone, so also
/// before `flutter pub get`.
///
/// As for pub, an entry under `workspace:` is a folder or a glob such as
/// `talks/*`, and a package may list more of them itself.
class Workspace {
  Workspace._(this.folders, this.missing);

  /// Reads the workspace whose root package is in the folder [root].
  ///
  /// Throws a [TalksFolderException] when a pubspec cannot be read.
  factory Workspace.of(String root) => Workspace._([], []).._add(root, root);

  /// The folder of every package but the root, in the order the pubspecs list
  /// them. Those of one glob go by name, so they are the same everywhere.
  final List<String> folders;

  /// The entries that name no package, relative to the root.
  final List<String> missing;

  void _add(String root, String folder) {
    final pubspec = readYaml(p.join(folder, "pubspec.yaml"));
    final entries = pubspec is YamlMap ? pubspec["workspace"] : null;
    if (entries is! YamlList) return;
    for (final entry in entries) {
      final found = _packagesAt("$entry", folder);
      if (found.isEmpty) {
        missing.add(
          p.posix.joinAll([
            if (folder != root) ...p.split(p.relative(folder, from: root)),
            "$entry",
          ]),
        );
      }
      for (final package in found) {
        if (package == root || folders.contains(package)) continue;
        folders.add(package);
        _add(root, package);
      }
    }
  }

  static List<String> _packagesAt(String entry, String folder) => [
    for (final path in _matches(entry, folder))
      if (File(p.join(path, "pubspec.yaml")).existsSync()) path,
  ];

  static List<String> _matches(String entry, String folder) {
    if (Glob.quote(entry) == entry) return [p.normalize(p.join(folder, entry))];
    try {
      return [
        for (final match in Glob(entry).listSync(root: folder))
          p.normalize(match.path),
      ]..sort();
    } on FormatException catch (error) {
      throw TalksFolderException(
        "${p.join(folder, "pubspec.yaml")} lists $entry under workspace:, "
        "which is no folder or glob: ${error.message}",
      );
    } on FileSystemException {
      return const [];
    }
  }
}
