import "dart:convert";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:yaml/yaml.dart";

/// Where a new talks folder gets the Presentor packages from.
sealed class FrameworkSource {
  const FrameworkSource();

  /// The packages of the framework a talks folder depends on, by their
  /// folder in the Presentor repository.
  static const packages = {
    "presentor": ".",
    "presentor_launcher": "packages/presentor_launcher",
    "presentor_test": "packages/presentor_test",
  };

  /// Every package of the Presentor repository by its folder: [packages],
  /// what they depend on themselves, and the packages a talk may add, such
  /// as `presentor_video`.
  static const allPackages = {
    ...packages,
    "presentor_cli": "packages/presentor_cli",
    "presentor_studio": "packages/presentor_studio",
    "presentor_timing": "packages/presentor_timing",
    "presentor_video": "packages/presentor_video",
  };

  /// The YAML lines under the key [package] of a `dependencies` section,
  /// indented for a pubspec, with the key itself.
  String dependency(String package);

  /// The root pubspec's `dependency_overrides` section, or nothing.
  ///
  /// The packages depend on each other by version, as published packages
  /// must, so a folder that takes them from a checkout or git points every
  /// one of them there; otherwise pub asks pub.dev for the ones the folder
  /// does not name itself.
  String get overrides =>
      "dependency_overrides:\n"
      "${allPackages.keys.map(dependency).join()}\n";
}

/// Whatever a talks folder uses already.
class FolderFramework extends FrameworkSource {
  /// Reads how the packages in [folders] depend on the framework, for a
  /// package in [target].
  FolderFramework(this.folders, {required this.target});

  /// The folders of the packages to look in, the first with an answer first.
  final List<String> folders;

  /// The folder of the package that will depend on it.
  final String target;

  @override
  String dependency(String package) {
    for (final folder in folders) {
      final yaml = readYaml(p.join(folder, "pubspec.yaml"));
      if (yaml is! YamlMap) continue;
      for (final section in const ["dependencies", "dev_dependencies"]) {
        if (yaml[section] case final YamlMap dependencies
            when dependencies.containsKey(package)) {
          return _written(package, dependencies[package], folder);
        }
      }
    }
    return const HostedFramework().dependency(package);
  }

  String _written(String package, Object? value, String folder) {
    if (value case {"path": final String path} when p.isRelative(path)) {
      final moved = p.relative(p.join(folder, path), from: target);
      return "  $package:\n    path: ${p.posix.joinAll(p.split(moved))}\n";
    }
    return "  $package: ${jsonEncode(value ?? "any")}\n";
  }
}

/// The versions published on pub.dev.
class HostedFramework extends FrameworkSource {
  /// Depends on [version] of every package.
  const HostedFramework([this.version = "^$cliVersion"]);

  /// The version constraint, such as `^0.1.0`.
  final String version;

  @override
  String dependency(String package) => "  $package: $version\n";

  @override
  String get overrides => "";
}

/// A checkout of the Presentor repository on this computer.
class PathFramework extends FrameworkSource {
  /// Depends on the checkout at [root], made absolute.
  PathFramework(String root) : root = p.normalize(p.absolute(root));

  /// The root of the checkout, absolute.
  final String root;

  @override
  String dependency(String package) =>
      "  $package:\n"
      "    path: ${p.normalize(p.join(root, FrameworkSource.allPackages[package]))}\n";
}

/// The Presentor repository at a git URL, at [ref] when given.
class GitFramework extends FrameworkSource {
  /// Depends on the repository at [url] and [ref].
  const GitFramework(this.url, [this.ref]);

  /// Reads `<url>[#ref]`.
  factory GitFramework.parse(String text) {
    final hash = text.lastIndexOf("#");
    if (hash < 0) return GitFramework(text);
    return GitFramework(text.substring(0, hash), text.substring(hash + 1));
  }

  /// The URL of the repository.
  final String url;

  /// The branch, tag or commit, or `null` for the default branch.
  final String? ref;

  @override
  String dependency(String package) {
    final folder = FrameworkSource.allPackages[package]!;
    return "  $package:\n"
        "    git:\n"
        "      url: $url\n"
        "${ref == null ? "" : "      ref: $ref\n"}"
        "${folder == "." ? "" : "      path: $folder\n"}";
  }
}
