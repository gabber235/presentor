import "dart:convert";
import "dart:io";

/// Gives the engine under `presentor_3d` names of its own, for the day it is
/// published. Run it from the root after `flutter pub get`:
///
/// ```
/// dart run tool/name_engine.dart <name>
/// ```
///
/// The changed copy cannot go to pub.dev alone: the package that ties it to
/// Flutter imports it by name, and the core they share knows its name too. So
/// all three are written to `third_party/` as `<name>`, `<name>_world` and
/// `<name>_core`, `presentor_3d` is pointed at them, and the old copy goes.
/// Licenses, authors, notices and changelogs stay as they are. It publishes
/// nothing: the copies stay private (`publish_to: none`) until someone takes
/// that line out.
///
/// The copies are made and looked over in a folder of their own first, so a
/// name that is taken or a copy that is not whole changes nothing.
void main(List<String> arguments) {
  if (arguments case [final name] when _isName.hasMatch(name)) {
    try {
      return _Naming(name).run();
    } on _Refusal catch (refusal) {
      stderr.writeln(refusal.reason);
      exitCode = 1;
      return;
    }
  }
  stderr.writeln("Usage: dart run tool/name_engine.dart <name in snake_case>");
  exitCode = 64;
}

final _isName = RegExp(r"^[a-z][a-z0-9_]*$");
final _use = RegExp(r"\b(packages?[:/])(scene_core|scene3d|flutter_scene)/");
final _line = RegExp(
  r"^(name: |  )(scene_core|scene3d|flutter_scene)(?=:|$)",
  multiLine: true,
);

/// What an app does not need of the engine.
const _left = {"test", "skills", "screenshots", "build", ".dart_tool"};

/// Why no names are given.
class _Refusal implements Exception {
  const _Refusal(this.reason);

  final String reason;
}

class _Naming {
  _Naming(String name)
    : names = {
        "flutter_scene": name,
        "scene3d": "${name}_world",
        "scene_core": "${name}_core",
      };

  /// The name each package gets, by the name it has.
  final Map<String, String> names;

  late final Map<String, Directory> _roots = () {
    final file = File(".dart_tool/package_config.json");
    final config = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    return {
      for (final package in (config["packages"]! as List).cast<Map>())
        package["name"] as String: Directory.fromUri(
          file.absolute.uri.resolve(package["rootUri"] as String),
        ),
    };
  }();

  void run() {
    _checkNames();
    final staged = Directory("third_party").createTempSync(".naming_");
    try {
      for (final MapEntry(key: old, value: name) in names.entries) {
        final copy = Directory("${staged.path}/$name");
        _copy(old, _roots[old]!, copy);
        _checkCopy(old, copy);
      }
      for (final MapEntry(key: old, value: name) in names.entries) {
        Directory("${staged.path}/$name").renameSync("third_party/$name");
        stdout.writeln("third_party/$name from $old");
      }
    } finally {
      staged.deleteSync(recursive: true);
    }
    Directory("third_party/scene3d").deleteSync(recursive: true);
    for (final entry in _ownFiles("packages/presentor_3d")) {
      if (entry is File && _isSource(entry.path)) {
        entry.writeAsStringSync(_renamed(entry.readAsStringSync()));
      }
    }
    final root = File("pubspec.yaml");
    root.writeAsStringSync(
      root.readAsStringSync().replaceFirst(
        "  scene3d:\n    path: third_party/scene3d\n",
        [
          for (final name in names.values)
            "  $name:\n    path: third_party/$name\n",
        ].join(),
      ),
    );
  }

  /// Everything in [folder], without what it links to, such as the pub cache
  /// that other projects share.
  List<FileSystemEntity> _ownFiles(String folder) =>
      Directory(folder).listSync(recursive: true, followLinks: false);

  void _checkNames() {
    for (final MapEntry(key: old, value: name) in names.entries) {
      if (_roots[old] == null) {
        throw _Refusal("There is no $old here. Run flutter pub get first.");
      }
      if (_roots.containsKey(name)) {
        throw _Refusal("There already is a package called $name.");
      }
      if (Directory("third_party/$name").existsSync()) {
        throw _Refusal("third_party/$name is there already.");
      }
    }
  }

  /// Refuses the [copy] of [old] when something of the original is missing.
  void _checkCopy(String old, Directory copy) {
    final name = names[old]!;
    String? read(String path) {
      final file = File("${copy.path}/$path");
      return file.existsSync() ? file.readAsStringSync() : null;
    }

    final pubspec = read("pubspec.yaml") ?? "";
    if (!pubspec.contains(RegExp("^name: $name\$", multiLine: true))) {
      throw _Refusal("The copy of $old did not get the name $name.");
    }
    if (!pubspec.contains(_private)) {
      throw _Refusal("The copy of $old could be published.");
    }
    for (final notice in ["LICENSE", "THIRD_PARTY_NOTICES.md"]) {
      final original = File("${_roots[old]!.path}/$notice");
      if (!original.existsSync()) {
        if (notice == "LICENSE") throw _Refusal("$old has no license.");
        continue;
      }
      if (read(notice) != original.readAsStringSync()) {
        throw _Refusal("The copy of $old lost its $notice.");
      }
    }
  }

  static final _private = RegExp(r"^publish_to: none\b", multiLine: true);

  void _copy(String old, Directory from, Directory to) {
    for (final entry in from.listSync(recursive: true, followLinks: false)) {
      if (entry is! File) continue;
      final path = entry.uri.path.substring(from.absolute.uri.path.length);
      final parts = path.split("/");
      if (_left.contains(parts.first)) continue;
      if (parts.first == "flutter_scene_generated" &&
          parts.last != ".gitignore") {
        continue;
      }
      final copy = File("${to.path}/$path")..createSync(recursive: true);
      if (!_isSource(path)) {
        entry.copySync(copy.path);
        continue;
      }
      final text = _renamed(entry.readAsStringSync());
      copy.writeAsStringSync(path == "pubspec.yaml" ? _own(text, old) : text);
    }
    final readme = File("${to.path}/README.md");
    readme.writeAsStringSync(
      "> A copy of [$old](https://pub.dev/packages/$old) for Presentor, under "
      "a name of its own. All credit goes to the authors of the original, "
      "whose license and notices are in this package. "
      "${old == "scene3d" ? "`PRESENTOR_CHANGES.md` lists what differs" : "Only names differ"}"
      ", so use the original unless you need that.\n\n"
      "${readme.existsSync() ? readme.readAsStringSync() : ""}",
    );
  }

  static bool _isSource(String path) =>
      path.endsWith(".dart") || path.endsWith("pubspec.yaml");

  String _renamed(String text) => text
      .replaceAllMapped(_use, (it) => "${it[1]}${names[it[2]]}/")
      .replaceAllMapped(_line, (it) => "${it[1]}${names[it[2]]}")
      .replaceAll(
        "engineAssetPackage = 'scene3d'",
        "engineAssetPackage = '${names["scene3d"]}'",
      )
      .replaceAll("shared/scene3d/", "shared/${names["scene3d"]}/");

  /// [pubspec] of the copy of [old], private. Its pages show where it comes
  /// from.
  String _own(String pubspec, String old) => pubspec
      .replaceFirst("resolution: workspace\n", "")
      .replaceAll(RegExp("^publish_to:.*\n", multiLine: true), "")
      .replaceFirstMapped(
        RegExp("^version: .*\n", multiLine: true),
        (it) => "${it[0]}publish_to: none\n",
      )
      .replaceFirst(
        RegExp("^description: .*", multiLine: true),
        "description: A copy of $old with the changes Presentor needs. Use the "
        "original unless you need those.",
      )
      .replaceFirst(RegExp("^screenshots:\n(  .*\n)+", multiLine: true), "");
}
