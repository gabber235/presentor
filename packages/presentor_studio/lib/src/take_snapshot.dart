import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_studio/src/shared_files.dart";
import "package:presentor_studio/src/studio_sound_files.dart";
import "package:yaml/yaml.dart";

/// Pins the local code, package resolution and assets used by a performance
/// of [talk] in [destination], or of every talk without one. Code and assets
/// are kept once in [shared]; what the tools rewrite in place, such as the
/// lockfile, is a copy.
///
/// Local are the packages inside [workspace] and those pub resolved from a
/// path outside it. Hosted, git and SDK packages stay where they are, as the
/// copied lockfile pins their versions.
Future<void> snapshotTakeSources(
  String workspace,
  String destination, {
  required SharedFiles shared,
  String? talk,
}) async {
  final sources = _Sources.of(workspace, talk: talk);
  final hashes = <String, String>{};
  void write(String name, List<int> bytes) {
    final file = File(p.join(destination, p.joinAll(p.posix.split(name))));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes, flush: true);
    hashes[name] = sha256.convert(bytes).toString();
  }

  for (final MapEntry(key: name, value: file) in sources.files.entries) {
    final bytes = file.readAsBytesSync();
    if (_rewritten.contains(p.posix.basename(name))) {
      write(name, bytes);
      continue;
    }
    hashes[name] = shared.place(
      bytes,
      p.join(destination, p.joinAll(p.posix.split(name))),
    );
  }
  for (final MapEntry(key: name, :value) in sources.resolution.entries) {
    write(name, utf8.encode(jsonEncode(value)));
  }
  await File(p.join(destination, _manifest)).writeAsString(
    jsonEncode({"presentorSources": 1, "talk": ?talk, "files": hashes}),
    flush: true,
  );
}

/// Checks a local immutable source archive before a renderer loads its code.
void verifyTakeSources(String directory) {
  final manifest = File(p.join(directory, _manifest));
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
    if (!file.existsSync() || file.sha256Hex != entry.value) {
      throw FormatException(
        "The recorded source ${entry.key} is missing or changed",
      );
    }
  }
}

/// Whether a recording made in [workspace] now would keep the same code and
/// assets as the archive in [directory]: none changed, added or removed.
bool takeSourcesMatch(String directory, String workspace) {
  final file = File(p.join(directory, _manifest));
  if (!file.existsSync()) return false;
  final value = jsonDecode(file.readAsStringSync());
  if (value is! Map || value["files"] is! Map) return false;
  final Map<String, File> current;
  try {
    current = _Sources.of(workspace, talk: value["talk"] as String?).files;
  } on FormatException {
    return false;
  }
  final recorded = {
    for (final MapEntry(:key, :value) in (value["files"] as Map).entries)
      if (!_resolution.contains(key)) "$key": value,
  };
  return recorded.length == current.length &&
      current.entries.every(
        (entry) =>
            recorded.containsKey(entry.key) &&
            entry.value.sha256Hex == recorded[entry.key],
      );
}

/// What stands for the code and assets [talk] of [workspace] runs with: the
/// content of every file and the Flutter that builds them. What a build makes
/// from these files does not count, as it comes after them.
String sourceStamp(String workspace, {required String talk}) {
  final sources = _Sources.of(workspace, talk: talk);
  final config = sources.resolution[_config]! as Map<String, Object?>;
  final said = [
    "${config["flutterVersion"]}",
    for (final MapEntry(key: name, value: file) in sources.files.entries)
      if (!p.posix.split(name).contains(_built)) "$name ${file.sha256Hex}",
  ]..sort();
  return sha256.convert(utf8.encode(said.join("\n"))).toString();
}

/// The files that go into an app from the package at [root]: its code, what its
/// pubspec names, and what its build hook reads. What a build makes from these
/// files does not count.
Iterable<File> packageSources(String root) => _LocalPackage(
  root,
  base: root,
  place: ".",
)._sources.values.where((file) => !p.split(file.path).contains(_built));

/// The folders of the packages of [workspace] whose files can change: those
/// inside it and those that pub resolved from a path outside it.
Iterable<String> localPackages(String workspace) {
  final root = p.canonicalize(workspace);
  final config = _Sources._resolved(root, _config);
  return _Sources._localPackages(
    root,
    (config["packages"] as List? ?? const []).cast<Map<String, Object?>>(),
  ).values.map((package) => package.root);
}

const _manifest = "snapshot.json";
const _config = ".dart_tool/package_config.json";
const _graph = ".dart_tool/package_graph.json";

/// What an archive writes anew, as its packages are in other places.
const _resolution = {_config, _graph};

/// The files the tools rewrite in place, which an archive never shares.
const _rewritten = {"pubspec.yaml", "pubspec.lock", ".flutter-version"};

/// The folder of a package that a build fills with the shaders it made.
const _built = "flutter_scene_generated";

/// The folder of an archive that holds the packages from outside the
/// workspace, each in a folder of its name.
const _outside = ".outside";

/// The folders next to an asset that hold it for sharper screens, such as
/// `2.0x`.
final _density = RegExp(r"^\d+(\.\d*)?x$");

/// The local code and assets a talk runs with.
class _Sources {
  _Sources._(this.files, this.resolution);

  /// Finds what [talk] of [workspace] runs with, or what every talk does
  /// without one.
  factory _Sources.of(String workspace, {String? talk}) {
    final root = p.canonicalize(workspace);
    final config = _resolved(root, _config);
    final graph = _resolved(root, _graph);
    final packages = (config["packages"]! as List).cast<Map<String, Object?>>();
    final nodes = (graph["packages"]! as List).cast<Map<String, Object?>>();
    final local = _localPackages(root, packages);
    final kept = _reachable(root, local, nodes, talk);
    final excluded = local.keys.toSet().difference(kept);
    packages.removeWhere((package) => excluded.contains(package["name"]));
    nodes.removeWhere((node) => excluded.contains(node["name"]));
    (graph["roots"]! as List).removeWhere(excluded.contains);
    for (final node in nodes) {
      for (final field in ["dependencies", "devDependencies"]) {
        (node[field] as List?)?.removeWhere(excluded.contains);
      }
    }

    final whole = _LocalPackage(root, base: root, place: ".");
    final files = <String, File>{
      ...whole._sources,
      for (final name in kept) ...?local[name]?._sources,
      for (final name in ["pubspec.lock", ".flutter-version"])
        if (File(p.join(root, name)) case final file when file.existsSync())
          name: file,
    };
    return _Sources._(files, {_config: config, _graph: graph});
  }

  /// Every file by its path in an archive, with `/` between its parts.
  final Map<String, File> files;

  /// The package configuration and graph of an archive with [files].
  final Map<String, Object> resolution;

  static Map<String, Object?> _resolved(String root, String name) {
    final file = File(p.join(root, p.joinAll(p.posix.split(name))));
    if (!file.existsSync()) {
      throw const FormatException(
        "The performance needs resolved packages; run flutter pub get",
      );
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  }

  /// The local ones of [packages] by name, each pointed at its place in an
  /// archive. The others are pointed at where they are.
  static Map<String, _LocalPackage> _localPackages(
    String root,
    List<Map<String, Object?>> packages,
  ) {
    final config = File(p.join(root, ".dart_tool", "package_config.json")).uri;
    final fromPath = _pathPackages(root);
    final local = <String, _LocalPackage>{};
    for (final package in packages) {
      final uri = config.resolve(package["rootUri"]! as String);
      if (!uri.isScheme("file")) continue;
      final name = package["name"]! as String;
      final path = p.normalize(File.fromUri(uri).path);
      final _LocalPackage found;
      if (p.equals(path, root) || p.isWithin(root, path)) {
        found = _LocalPackage(path, base: root, place: ".");
      } else if (fromPath.contains(name)) {
        found = _LocalPackage(path, base: path, place: "$_outside/$name");
      } else {
        package["rootUri"] = "$uri";
        continue;
      }
      local[name] = found;
      package["rootUri"] = "${p.posix.join("..", found._nameOf(path))}/";
    }
    return local;
  }

  /// The names of the packages the lockfile of [root] resolved from a path.
  /// Nothing pins what is in one.
  static Set<String> _pathPackages(String root) {
    final file = File(p.join(root, "pubspec.lock"));
    if (!file.existsSync()) return const {};
    final lock = loadYaml(file.readAsStringSync());
    final packages = lock is YamlMap ? lock["packages"] : null;
    if (packages is! YamlMap) return const {};
    return {
      for (final MapEntry(:key, :value) in packages.entries)
        if (value is YamlMap && value["source"] == "path") "$key",
    };
  }

  /// The names of the packages [talk], the launcher and Presentor use. The
  /// launcher itself is one, but not what only it depends on: those are the
  /// other talks.
  static Set<String> _reachable(
    String root,
    Map<String, _LocalPackage> local,
    List<Map<String, Object?>> nodes,
    String? talk,
  ) {
    final dependencies = {
      for (final node in nodes)
        node["name"]! as String: (node["dependencies"]! as List).cast<String>(),
    };
    final kept = {
      for (final MapEntry(key: name, value: package) in local.entries)
        if (package._isLauncher) name,
    };
    final pending = {
      ?talk,
      "presentor",
      "presentor_launcher",
      "presentor_test",
      for (final MapEntry(key: name, value: package) in local.entries)
        if (package.root == root || talk == null) name,
    };
    while (pending.isNotEmpty) {
      final name = pending.first;
      pending.remove(name);
      if (!kept.add(name)) continue;
      pending.addAll(dependencies[name] ?? const []);
    }
    return kept;
  }
}

/// A package whose files an archive keeps. What is below [base] goes to the
/// same path below [place] in the archive.
class _LocalPackage {
  _LocalPackage(this.root, {required this.base, required this.place});

  final String root;
  final String base;
  final String place;

  late final YamlMap? _pubspec = () {
    final file = File(p.join(root, "pubspec.yaml"));
    if (!file.existsSync()) return null;
    final yaml = loadYaml(file.readAsStringSync());
    return yaml is YamlMap ? yaml : null;
  }();

  bool get _isLauncher => switch (_pubspec?["presentor"]) {
    final YamlMap settings => settings["launcher"] == true,
    _ => false,
  };

  /// Whether it has something built for it, such as shaders, from files that
  /// its pubspec does not name.
  bool get _hasHook => Directory(p.join(root, "hook")).existsSync();

  String _nameOf(String path) => p.posix.normalize(
    p.posix.joinAll([place, ...p.split(p.relative(path, from: base))]),
  );

  Map<String, File> get _sources {
    final pubspec = _pubspec;
    if (pubspec == null) return const {};
    return {
      for (final file in [
        File(p.join(root, "pubspec.yaml")),
        ..._below("lib"),
        ..._below("bin"),
        ..._below("hook"),
        if (_hasHook) ..._below("shaders"),
        if (pubspec["flutter"] case final YamlMap flutter) ...[
          for (final asset in _assetsOf(flutter)) ..._declared(asset),
          for (final other in _othersOf(flutter)) ..._below(other),
        ],
      ])
        if (p.isWithin(base, file.path)) _nameOf(file.path): file,
    };
  }

  static Iterable<String> _assetsOf(YamlMap flutter) => [
    if (flutter["assets"] case final YamlList assets)
      for (final asset in assets)
        if (asset is YamlMap ? asset["path"] : asset case final String path)
          path,
  ];

  static Iterable<String> _othersOf(YamlMap flutter) => [
    if (flutter["fonts"] case final YamlList families)
      for (final family in families.whereType<YamlMap>())
        if (family["fonts"] case final YamlList fonts)
          for (final font in fonts.whereType<YamlMap>())
            if (font["asset"] case final String path) path,
    if (flutter["shaders"] case final YamlList shaders)
      ...shaders.whereType<String>(),
  ];

  Iterable<File> _below(String name) {
    final path = p.normalize(p.join(root, name));
    return switch (FileSystemEntity.typeSync(path)) {
      FileSystemEntityType.file => [File(path)],
      FileSystemEntityType.directory => Directory(
        path,
      ).listSync(recursive: true).whereType<File>(),
      _ => const [],
    };
  }

  /// The files of the asset [name], with those Flutter picks instead of it on
  /// sharper screens.
  Iterable<File> _declared(String name) {
    final path = p.normalize(p.join(root, name));
    if (!FileSystemEntity.isFileSync(path)) return _below(name);
    return [
      File(path),
      for (final folder in File(path).parent.listSync().whereType<Directory>())
        if (_density.hasMatch(p.basename(folder.path)))
          if (File(p.join(folder.path, p.basename(path))) case final sharp
              when sharp.existsSync())
            sharp,
    ];
  }
}
