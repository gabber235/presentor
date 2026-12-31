import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:test/test.dart";

final _tool = File("../../tool/name_engine.dart").absolute.path;

/// A folder with the three packages of the engine, of which one is the copy in
/// `third_party`, as the tool finds them.
class _Folder {
  _Folder() {
    addTearDown(() => root.deleteSync(recursive: true));
    for (final name in ["flutter_scene", "scene3d", "scene_core"]) {
      write("${_placeOf(name)}/pubspec.yaml", """
name: $name
description: The original.
version: 1.2.3

dependencies:
  scene_core: 1.2.3
""");
      write("${_placeOf(name)}/LICENSE", "The license of $name");
      write(
        "${_placeOf(name)}/lib/$name.dart",
        'import "package:scene_core/scene_core.dart";',
      );
    }
    write(
      "packages/presentor_3d/lib/a.dart",
      'import "package:scene3d/scene3d.dart";',
    );
    write("pubspec.yaml", """
dependency_overrides:
  scene3d:
    path: third_party/scene3d
""");
    write(
      ".dart_tool/package_config.json",
      jsonEncode({
        "packages": [
          for (final name in ["flutter_scene", "scene3d", "scene_core"])
            {"name": name, "rootUri": "../${_placeOf(name)}/"},
        ],
      }),
    );
  }

  final root = Directory.systemTemp.createTempSync("name_engine");

  static String _placeOf(String name) =>
      name == "scene3d" ? "third_party/scene3d" : "cache/$name";

  void write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  String read(String path) => File(p.join(root.path, path)).readAsStringSync();

  /// Every file by its path, with what it says.
  Map<String, String> get files => {
    for (final file in root.listSync(recursive: true).whereType<File>())
      p.posix.joinAll(p.split(p.relative(file.path, from: root.path))): file
          .readAsStringSync(),
  };

  ProcessResult name(String name) => Process.runSync(
    Platform.resolvedExecutable,
    [_tool, name],
    workingDirectory: root.path,
  );
}

void main() {
  test("the engine gets names of its own and stays private", () {
    final folder = _Folder();
    final done = folder.name("show_scene");
    expect(done.exitCode, 0, reason: "${done.stderr}");
    for (final (name, old) in [
      ("show_scene", "flutter_scene"),
      ("show_scene_world", "scene3d"),
      ("show_scene_core", "scene_core"),
    ]) {
      expect(
        folder.read("third_party/$name/pubspec.yaml"),
        allOf(contains("name: $name\n"), contains("publish_to: none\n")),
        reason: "Nobody should publish $name by accident",
      );
      expect(
        folder.read("third_party/$name/LICENSE"),
        "The license of $old",
        reason: "$name should keep the license of $old",
      );
      expect(
        folder.read("third_party/$name/lib/$old.dart"),
        contains("package:show_scene_core/"),
        reason: "$name should use the core by its new name",
      );
    }
    expect(
      Directory(p.join(folder.root.path, "third_party")).listSync(),
      hasLength(3),
      reason: "The old copy should be gone, and nothing else left behind",
    );
    expect(
      folder.read("packages/presentor_3d/lib/a.dart"),
      contains("package:show_scene_world/"),
      reason: "The 3D package should use the new names",
    );
  });

  test("a name that is taken changes nothing", () {
    for (final name in ["scene3d", "flutter_scene", "scene", "mine"]) {
      final folder = _Folder();
      if (name == "scene") folder.write("third_party/scene_world/a", "kept");
      if (name == "mine") folder.write("third_party/mine_core/a", "kept");
      final before = folder.files;
      final done = folder.name(name);
      expect(done.exitCode, 1, reason: "$name should be refused");
      expect(
        "${done.stderr}",
        contains("already"),
        reason: "It should say what is in the way of $name",
      );
      expect(folder.files, before, reason: "$name should leave all as it was");
    }
  });

  test("an engine without its license is not copied", () {
    final folder = _Folder();
    File(p.join(folder.root.path, "third_party/scene3d/LICENSE")).deleteSync();
    final before = folder.files;
    final done = folder.name("show_scene");
    expect(done.exitCode, 1, reason: "It should be refused");
    expect("${done.stderr}", contains("license"), reason: "It should say why");
    expect(folder.files, before, reason: "All should stay as it was");
  });
}
