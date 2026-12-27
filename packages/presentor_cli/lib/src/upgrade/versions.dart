import "dart:async";
import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/create/framework_source.dart";
import "package:pub_semver/pub_semver.dart";
import "package:yaml/yaml.dart";
import "package:yaml_edit/yaml_edit.dart";

/// Asks for the latest published version of the framework; `null` when it
/// cannot tell.
typedef LatestVersion = Future<String?> Function();

/// Whether [candidate] is a later version than [current]. False when either
/// is not a version.
bool isNewer(String? candidate, String? current) {
  if (candidate == null || current == null) return false;
  try {
    return Version.parse(candidate) > Version.parse(current);
  } on FormatException {
    return false;
  }
}

/// Asks pub.dev, or the server `PUB_HOSTED_URL` names, as pub does, for the
/// latest version of the `presentor` package. Returns `null` on any failure
/// or after [timeout]; never throws.
Future<String?> latestFromPubDev({
  Duration timeout = const Duration(seconds: 4),
}) async {
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = "presentor-cli";
  try {
    final request = await client
        .getUrl(
          Uri.parse(
            "${Platform.environment["PUB_HOSTED_URL"] ?? "https://pub.dev"}"
            "/api/packages/presentor",
          ),
        )
        .timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, "application/json");
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) return null;
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    return latestVersionOf(body);
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// The latest version in [body], pub.dev's JSON answer for a package, or
/// `null` when it holds none.
String? latestVersionOf(String body) {
  try {
    final json = jsonDecode(body);
    if (json case {"latest": {"version": final String version}}) return version;
  } on FormatException {
    return null;
  }
  return null;
}

/// How a talks folder gets the framework, read from a pubspec.
sealed class FrameworkUse {
  const FrameworkUse();
}

/// From pub.dev with [constraint], such as `^0.1.0`.
class HostedUse extends FrameworkUse {
  /// Hosted with [constraint].
  const HostedUse(this.constraint);

  /// The version constraint as written.
  final String constraint;

  /// The lowest version the constraint allows, or `null` when it names
  /// none.
  String? get floor {
    try {
      final parsed = VersionConstraint.parse(constraint);
      if (parsed is Version) return "$parsed";
      if (parsed is VersionRange) return parsed.min?.toString();
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// From a checkout on this computer.
class PathUse extends FrameworkUse {
  /// Used by path.
  const PathUse();
}

/// From a git repository.
class GitUse extends FrameworkUse {
  /// Used from git.
  const GitUse();
}

/// How the pubspec [text] gets `presentor`, or `null` when it does not. What
/// it overrides counts before what it depends on, as it does for pub.
FrameworkUse? frameworkUseOf(String text) {
  final yaml = loadYaml(text);
  if (yaml is! YamlMap) return null;
  for (final section in const [
    "dependency_overrides",
    "dependencies",
    "dev_dependencies",
  ]) {
    final dependencies = yaml[section];
    if (dependencies is! YamlMap) continue;
    final entry = dependencies["presentor"];
    if (entry == null && !dependencies.containsKey("presentor")) continue;
    return switch (entry) {
      null => const HostedUse("any"),
      final String constraint => HostedUse(constraint),
      final YamlMap map when map.containsKey("path") => const PathUse(),
      final YamlMap map when map.containsKey("git") => const GitUse(),
      final YamlMap map => HostedUse("${map["version"] ?? "any"}"),
      _ => null,
    };
  }
  return null;
}

/// The pubspec [text] with every hosted dependency on a framework package
/// set to `^[version]`; the rest of the text as it was.
String bumpFramework(String text, String version) {
  final editor = YamlEditor(text);
  final yaml = loadYaml(text);
  if (yaml is! YamlMap) return text;
  for (final section in const [
    "dependency_overrides",
    "dependencies",
    "dev_dependencies",
  ]) {
    final dependencies = yaml[section];
    if (dependencies is! YamlMap) continue;
    for (final package in FrameworkSource.allPackages.keys) {
      final (path, constraint) = switch (dependencies[package]) {
        final String constraint => ([section, package], constraint),
        {"version": final String constraint} => (
          [section, package, "version"],
          constraint,
        ),
        _ => (const <String>[], null),
      };
      if (constraint == null || constraint == "^$version") continue;
      editor.update(path, "^$version");
    }
  }
  return editor.toString();
}

/// The version of each framework package that the `pubspec.lock` [text]
/// resolved, by its name.
Map<String, String> resolvedFramework(String text) {
  final yaml = loadYaml(text);
  final packages = yaml is YamlMap ? yaml["packages"] : null;
  return {
    if (packages is YamlMap)
      for (final package in FrameworkSource.allPackages.keys)
        if (packages[package] case {"version": final String version})
          package: version,
  };
}
