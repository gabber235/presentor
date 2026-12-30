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
/// nothing.
void main(List<String> arguments) {
  if (arguments case [final name] when _isName.hasMatch(name)) {
    return _Naming(name).run();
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
    for (final MapEntry(key: old, value: name) in names.entries) {
      _copy(old, _roots[old]!, Directory("third_party/$name"));
      stdout.writeln("third_party/$name from $old");
    }
    Directory("third_party/scene3d").deleteSync(recursive: true);
    // The folders of the platforms link to the pub cache, which others share.
    for (final entry in Directory(
      "packages/presentor_3d",
    ).listSync(recursive: true, followLinks: false)) {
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

  /// [pubspec] of the copy of [old]. Its pages show where it comes from.
  String _own(String pubspec, String old) => pubspec
      .replaceFirst("resolution: workspace\n", "")
      .replaceFirst(
        RegExp("^description: .*", multiLine: true),
        "description: A copy of $old with the changes Presentor needs. Use the "
        "original unless you need those.",
      )
      .replaceFirst(RegExp("^screenshots:\n(  .*\n)+", multiLine: true), "");
}
