import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_studio/src/shared_files.dart";
import "package:yaml/yaml.dart";

/// Pins the local code, package resolution and assets used by a performance
/// in [destination]. Code and assets are kept once in [shared]; what the
/// tools rewrite in place, such as the lockfile, is a copy. External packages
/// retain the versions of the copied lockfile.
Future<void> snapshotTakeSources(
  String workspace,
  String destination, {
  required SharedFiles shared,
  String? talk,
}) async {
  final root = p.canonicalize(workspace);
  final target = Directory(destination);
  await target.create(recursive: true);
  final configFile = File(p.join(root, ".dart_tool", "package_config.json"));
  if (!configFile.existsSync()) {
    throw const FormatException(
      "The performance needs a resolved package configuration",
    );
  }
  final config =
      jsonDecode(await configFile.readAsString()) as Map<String, Object?>;
  final packages = (config["packages"]! as List).cast<Map<String, Object?>>();
  final hashes = <String, String>{};
  final copied = <String>{};

  Future<void> copy(File source, {bool own = false}) async {
    final path = p.normalize(source.absolute.path);
    if (!p.isWithin(root, path) || !copied.add(path)) return;
    final relative = p.relative(path, from: root);
    final bytes = await source.readAsBytes();
    final to = p.join(destination, relative);
    final name = p.posix.joinAll(p.split(relative));
    if (!own) {
      hashes[name] = shared.place(bytes, to);
      return;
    }
    await Directory(p.dirname(to)).create(recursive: true);
    await File(to).writeAsBytes(bytes, flush: true);
    hashes[name] = sha256.convert(bytes).toString();
  }

  Future<void> tree(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.file) return copy(File(path));
    if (type != FileSystemEntityType.directory) return;
    await for (final entity in Directory(
      path,
    ).list(recursive: true, followLinks: false)) {
      if (entity is File) await copy(entity);
    }
  }

  final roots = <String>{root};
  final paths = <String, String>{};
  for (final package in packages) {
    final uri = configFile.uri.resolve(package["rootUri"]! as String);
    if (uri.scheme != "file") continue;
    final path = p.normalize(File.fromUri(uri).path);
    if (path == root || p.isWithin(root, path)) {
      paths[package["name"]! as String] = path;
      final local = p.join(destination, p.relative(path, from: root));
      package["rootUri"] =
          "${p.url.joinAll(p.split(p.relative(local, from: p.join(destination, ".dart_tool"))))}/";
    } else {
      package["rootUri"] = uri.toString();
    }
  }
  final keep = <String>{};
  final pending = <String>{
    ?talk,
    "presentor",
    "presentor_launcher",
    "presentor_test",
  };
  final definitions = <String, YamlMap>{};
  for (final MapEntry(key: name, value: path) in paths.entries) {
    final file = File(p.join(path, "pubspec.yaml"));
    if (!await file.exists()) continue;
    final yaml = loadYaml(await file.readAsString());
    if (yaml is! YamlMap) continue;
    definitions[name] = yaml;
    final settings = yaml["presentor"];
    if (settings is YamlMap && settings["launcher"] == true) {
      keep.add(name);
    }
    if (path == root || talk == null) pending.add(name);
  }
  while (pending.isNotEmpty) {
    final name = pending.first;
    pending.remove(name);
    if (!keep.add(name)) continue;
    final dependencies = definitions[name]?["dependencies"];
    if (dependencies is YamlMap) {
      pending.addAll(dependencies.keys.whereType<String>());
    }
  }
  final excluded = paths.keys.toSet().difference(keep);
  packages.removeWhere((entry) => excluded.contains(entry["name"]));
  roots.addAll(keep.map((name) => paths[name]).nonNulls);
  for (final packageRoot in roots) {
    final pubspec = File(p.join(packageRoot, "pubspec.yaml"));
    if (!pubspec.existsSync()) continue;
    await copy(pubspec, own: true);
    await tree(p.join(packageRoot, "lib"));
    await tree(p.join(packageRoot, "bin"));
    final yaml = loadYaml(await pubspec.readAsString());
    final flutter = yaml is YamlMap ? yaml["flutter"] : null;
    if (flutter is! YamlMap) continue;
    final assets = flutter["assets"];
    if (assets is YamlList) {
      for (final asset in assets) {
        final path = asset is String
            ? asset
            : asset is YamlMap
            ? asset["path"]
            : null;
        if (path is String) await tree(p.join(packageRoot, path));
      }
    }
    final fonts = flutter["fonts"];
    if (fonts is YamlList) {
      for (final family in fonts) {
        if (family is! YamlMap || family["fonts"] is! YamlList) continue;
        for (final font in family["fonts"] as YamlList) {
          if (font is YamlMap && font["asset"] is String) {
            await tree(p.join(packageRoot, font["asset"] as String));
          }
        }
      }
    }
    final shaders = flutter["shaders"];
    if (shaders is YamlList) {
      for (final shader in shaders.whereType<String>()) {
        await tree(p.join(packageRoot, shader));
      }
    }
  }
  for (final name in ["pubspec.lock", ".flutter-version"]) {
    final file = File(p.join(root, name));
    if (file.existsSync()) await copy(file, own: true);
  }
  Future<void> saveConfig(String name, Object data) async {
    final file = File(p.join(destination, ".dart_tool", name));
    await file.parent.create(recursive: true);
    final bytes = utf8.encode(jsonEncode(data));
    await file.writeAsBytes(bytes, flush: true);
    hashes[".dart_tool/$name"] = sha256.convert(bytes).toString();
  }

  await saveConfig("package_config.json", config);
  final graphFile = File(p.join(root, ".dart_tool", "package_graph.json"));
  if (await graphFile.exists()) {
    final graph = jsonDecode(await graphFile.readAsString()) as Map;
    (graph["roots"] as List).removeWhere(excluded.contains);
    final nodes = (graph["packages"] as List).cast<Map>()
      ..removeWhere((node) => excluded.contains(node["name"]));
    for (final node in nodes) {
      for (final field in ["dependencies", "devDependencies"]) {
        (node[field] as List?)?.removeWhere(excluded.contains);
      }
    }
    await saveConfig("package_graph.json", graph);
  }
  await File(p.join(destination, "snapshot.json")).writeAsString(
    jsonEncode({"presentorSources": 1, "files": hashes}),
    flush: true,
  );
}

/// Checks a local immutable source archive before a renderer loads its code.
void verifyTakeSources(String directory) {
  final manifest = File(p.join(directory, "snapshot.json"));
  if (!manifest.existsSync()) {
    throw const FormatException(
      "The performance's source snapshot is incomplete",
    );
  }
  final value = jsonDecode(manifest.readAsStringSync());
  if (value is! Map ||
      value["presentorSources"] != 1 ||
      value["files"] is! Map) {
    throw const FormatException(
      "This version cannot read the performance's source snapshot",
    );
  }
  for (final entry in (value["files"] as Map).entries) {
    final path = p.normalize(p.join(directory, "${entry.key}"));
    if (!p.isWithin(p.normalize(directory), path)) {
      throw const FormatException("A source snapshot path leaves its folder");
    }
    final file = File(path);
    if (!file.existsSync() ||
        sha256.convert(file.readAsBytesSync()).toString() != entry.value) {
      throw FormatException(
        "The recorded source ${entry.key} is missing or changed",
      );
    }
  }
}

/// Whether the current workspace still has the recorded code and assets.
/// The copied package configuration points into the archive and is excluded.
bool takeSourcesMatch(String directory, String workspace) {
  final file = File(p.join(directory, "snapshot.json"));
  if (!file.existsSync()) return false;
  final value = jsonDecode(file.readAsStringSync());
  if (value is! Map || value["files"] is! Map) return false;
  for (final entry in (value["files"] as Map).entries) {
    if (entry.key == ".dart_tool/package_config.json" ||
        entry.key == ".dart_tool/package_graph.json") {
      continue;
    }
    final path = p.normalize(p.join(workspace, "${entry.key}"));
    if (!p.isWithin(p.normalize(workspace), path)) return false;
    final current = File(path);
    if (!current.existsSync() ||
        sha256.convert(current.readAsBytesSync()).toString() != entry.value) {
      return false;
    }
  }
  return true;
}
