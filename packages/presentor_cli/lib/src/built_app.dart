import "dart:io";

import "package:path/path.dart" as p;

/// An app that `flutter build` made in the launcher, and where
/// `presentor build` puts its copy, named after the talk.
class BuiltApp {
  BuiltApp._({
    required this.from,
    required this.to,
    required this.rename,
    this.macApp,
  });

  /// The app [platform] built from [launcher] (its folder [launcherPath])
  /// in the build mode of [flags], copied to `build/apps/<name>/<platform>`
  /// in the talks folder at [root].
  ///
  /// `null` for a platform whose output stays where Flutter puts it, such
  /// as `apk` or `ios`.
  static BuiltApp? of({
    required String platform,
    required String launcher,
    required String launcherPath,
    required String root,
    required String name,
    required Iterable<String> flags,
  }) {
    final mode = flags.contains("--debug")
        ? "debug"
        : flags.contains("--profile")
        ? "profile"
        : "release";
    final to = p.join(root, "build", "apps", name, platform);
    final build = p.join(launcherPath, "build");
    switch (platform) {
      case "linux":
        // Flutter builds for the machine's own architecture.
        final arch = ["x64", "arm64"].firstWhere(
          (arch) => Directory(p.join(build, "linux", arch)).existsSync(),
          orElse: () => "x64",
        );
        return BuiltApp._(
          from: p.join(build, "linux", arch, mode, "bundle"),
          to: to,
          rename: (launcher, name),
        );
      case "windows":
        return BuiltApp._(
          from: p.join(build, "windows", "x64", "runner", _title(mode)),
          to: to,
          rename: ("$launcher.exe", "$name.exe"),
        );
      case "macos":
        // The bundle carries the launcher's product name, which may differ
        // from its package name, so the copy finds the one .app there.
        final products = p.join(build, "macos", "Build", "Products");
        return BuiltApp._(
          from: p.join(products, _title(mode)),
          to: to,
          rename: null,
          macApp: "$name.app",
        );
      case "web":
        return BuiltApp._(from: p.join(build, "web"), to: to, rename: null);
    }
    return null;
  }

  /// The folder Flutter wrote the app to.
  final String from;

  /// The folder the copy goes to.
  final String to;

  /// The executable's name in [from] and its name in the copy.
  final (String, String)? rename;

  /// The name of the copied macOS app bundle, such as `starlink.app`.
  final String? macApp;

  /// The app itself in the copy: the executable, the app bundle or, for the
  /// web, the folder.
  String get app => switch ((rename, macApp)) {
    ((_, final name), _) => p.join(to, name),
    (_, final bundle?) => p.join(to, bundle),
    _ => to,
  };

  /// Replaces [to] with a fresh copy of the app.
  Future<void> copy() async {
    final target = Directory(to);
    if (target.existsSync()) target.deleteSync(recursive: true);
    target.createSync(recursive: true);
    if (macApp case final bundle?) {
      final apps = Directory(from)
          .listSync()
          .whereType<Directory>()
          .where((dir) => dir.path.endsWith(".app"))
          .toList();
      if (apps.length != 1) {
        throw StateError("Expected one .app in $from, found ${apps.length}");
      }
      await _copyTree(apps.single.path, p.join(to, bundle));
      return;
    }
    await _copyTree(from, to, contents: true);
    if (rename case (final old, final name) when old != name) {
      File(p.join(to, old)).renameSync(p.join(to, name));
    }
  }

  static String _title(String mode) =>
      "${mode[0].toUpperCase()}${mode.substring(1)}";
}

/// Copies [from] to [to], keeping symbolic links (a macOS app bundle holds
/// them in its frameworks). With [contents] [to] exists and receives what
/// [from] holds.
Future<void> _copyTree(String from, String to, {bool contents = false}) async {
  if (Platform.isWindows) {
    _copyDirectory(Directory(from), Directory(to));
    return;
  }
  final result = await Process.run("cp", [
    "-R",
    if (contents) "$from/." else from,
    to,
  ]);
  if (result.exitCode != 0) {
    throw ProcessException("cp", [from, to], "${result.stderr}");
  }
}

void _copyDirectory(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final entity in from.listSync()) {
    final target = p.join(to.path, p.basename(entity.path));
    switch (entity) {
      case Directory():
        _copyDirectory(entity, Directory(target));
      case File():
        entity.copySync(target);
      default:
    }
  }
}
