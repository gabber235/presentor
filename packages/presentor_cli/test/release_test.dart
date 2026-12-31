@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:test/test.dart";
import "package:yaml/yaml.dart";

const _repository = "../..";

bool _mayBePublished(Directory package) =>
    (loadYaml(File("${package.path}/pubspec.yaml").readAsStringSync())
        as Map)["publish_to"] !=
    "none";

void main() {
  final config =
      jsonDecode(
            File("$_repository/release-please-config.json").readAsStringSync(),
          )
          as Map<String, Object?>;
  final released = {
    for (final MapEntry(key: folder, value: package)
        in (config["packages"]! as Map<String, Object?>).entries)
      (package! as Map)["component"] as String: folder,
  };

  test("every package that may be published is released", () {
    final packages = {
      "presentor": ".",
      for (final folder in Directory(
        "$_repository/packages",
      ).listSync().whereType<Directory>())
        if (_mayBePublished(folder))
          folder.uri.pathSegments.reversed.skip(1).first:
              "packages/${folder.uri.pathSegments.reversed.skip(1).first}",
    };
    expect(
      released,
      packages,
      reason: "release-please-config.json should name every such package",
    );
    expect(
      ((config["plugins"]! as List).single as Map)["components"],
      unorderedEquals(packages.keys),
      reason: "every package should share the one version",
    );
    expect(
      (jsonDecode(
                File(
                  "$_repository/.release-please-manifest.json",
                ).readAsStringSync(),
              )
              as Map)
          .keys,
      unorderedEquals(packages.values),
      reason: "the manifest should know the version of every package",
    );
  });

  test("only what needs our copy of the engine stays private", () {
    List<String> privateIn(String folder) => [
      for (final package in Directory(
        "$_repository/$folder",
      ).listSync().whereType<Directory>())
        if (!_mayBePublished(package))
          package.uri.pathSegments.reversed.skip(1).first,
    ];
    expect(privateIn("packages"), [
      "presentor_3d",
    ], reason: "any other package without a release would be forgotten");
    expect(
      Directory("$_repository/third_party")
          .listSync()
          .whereType<Directory>()
          .where(_mayBePublished)
          .map((package) => package.path),
      isEmpty,
      reason: "a changed copy should never go out under the original's name",
    );
  });

  test("the tag of every released package publishes that package", () {
    final workflow =
        loadYaml(
              File(
                "$_repository/.github/workflows/publish.yml",
              ).readAsStringSync(),
            )
            as YamlMap;
    final patterns = [
      for (final glob
          in ((workflow["on"] as Map)["push"] as Map)["tags"] as List)
        RegExp("^${"$glob".replaceAll(".", r"\.").replaceAll("*", "[^/]*")}\$"),
    ];
    for (final MapEntry(key: name, value: folder) in released.entries) {
      expect(
        patterns.any((pattern) => pattern.hasMatch("$name-v1.0.0")),
        isTrue,
        reason: "the tag of $name should start the publish workflow",
      );
      final found = Process.runSync(
        "$_repository/.github/scripts/package_dir.sh",
        [name],
      );
      expect(
        "${found.stdout}".trim(),
        folder,
        reason: "the publish workflow should find the folder of $name",
      );
    }
  });
}
