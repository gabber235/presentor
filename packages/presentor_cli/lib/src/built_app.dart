import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";

/// A platform `presentor build` makes an app for.
enum BuildPlatform {
  /// An app bundle for macOS.
  macos,

  /// A folder with an executable for Linux.
  linux,

  /// A folder with an executable for Windows.
  windows,

  /// A web page, which plays no sound of the studio.
  web;

  /// The one called [name], or `null`.
  static BuildPlatform? named(String name) =>
      values.where((platform) => platform.name == name).firstOrNull;

  /// The platform of this computer.
  static BuildPlatform get ofThisComputer =>
      named(Platform.operatingSystem) ?? linux;
}

/// An app that `flutter build` made in the launcher, and where
/// `presentor build` puts its copy, named after the talk.
class BuiltApp {
  BuiltApp._({
    required this.platform,
    required this.from,
    required this.to,
    required this.launches,
    this.rename,
    this.macProduct,
  });

  /// The app [platform] built from [launcher] (its folder [launcherPath])
  /// in the build mode of [flags], copied to `build/apps/<name>/<platform>`
  /// in the talks folder at [root]. On macOS the bundle is called [product].
  factory BuiltApp.of({
    required BuildPlatform platform,
    required String launcher,
    required String launcherPath,
    required String root,
    required String name,
    required Iterable<String> flags,
    String? product,
  }) {
    final mode = flags.contains("--debug")
        ? "debug"
        : flags.contains("--profile")
        ? "profile"
        : "release";
    final to = p.join(root, "build", "apps", name, platform.name);
    final build = p.join(launcherPath, "build");
    switch (platform) {
      case BuildPlatform.linux:
        return BuiltApp._(
          platform: platform,
          from: p.join(_ofThisMachine(build, "linux"), mode, "bundle"),
          to: to,
          launches: name,
          rename: launcher,
        );
      case BuildPlatform.windows:
        return BuiltApp._(
          platform: platform,
          from: p.join(
            _ofThisMachine(build, "windows"),
            "runner",
            _title(mode),
          ),
          to: to,
          launches: "$name.exe",
          rename: "$launcher.exe",
        );
      case BuildPlatform.macos:
        return BuiltApp._(
          platform: platform,
          from: p.join(build, "macos", "Build", "Products", _title(mode)),
          to: to,
          launches: "$name.app",
          macProduct: "${product ?? name}.app",
        );
      case BuildPlatform.web:
        return BuiltApp._(
          platform: platform,
          from: p.join(build, "web"),
          to: to,
          launches: "index.html",
        );
    }
  }

  /// The folder of the architecture Flutter built [platform] for, which is
  /// the machine's own.
  static String _ofThisMachine(String build, String platform) {
    final folders = [
      for (final arch in ["x64", "arm64"]) p.join(build, platform, arch),
    ];
    return folders.firstWhere(
      (folder) => Directory(folder).existsSync(),
      orElse: () => folders.first,
    );
  }

  /// The platform it runs on.
  final BuildPlatform platform;

  /// The folder Flutter wrote the app to.
  final String from;

  /// The folder the copy goes to.
  final String to;

  /// The name in the copy of what opens the app.
  final String launches;

  /// The name in [from] of the executable that is called [launches] in the
  /// copy.
  final String? rename;

  /// The name of the macOS app bundle in [from].
  final String? macProduct;

  /// The app itself in the copy: the executable, the app bundle or, for the
  /// web, the folder to serve.
  String get app => platform == BuildPlatform.web ? to : p.join(to, launches);

  /// Replaces [to] with a fresh copy of the app, once that is whole; until
  /// then the last copy stays.
  ///
  /// Throws a [CommandException] when there is no app to copy, or when the
  /// last one cannot be replaced, such as while it runs on Windows.
  Future<void> copy() async {
    final target = Directory(to);
    final fresh = Directory("$to.new-$pid");
    final last = Directory("$to.old-$pid");
    if (!Directory(from).existsSync()) {
      throw CommandException("Flutter left no app in $from");
    }
    try {
      fresh.createSync(recursive: true);
      await _fill(fresh.path);
      if (target.existsSync()) target.renameSync(last.path);
      try {
        fresh.renameSync(to);
      } on FileSystemException {
        if (last.existsSync()) last.renameSync(to);
        rethrow;
      }
    } on FileSystemException catch (error) {
      throw CommandException(
        "Could not put the new app in $to: ${error.osError ?? error.message}. "
        "Close the app when it is open and build again; an app built earlier "
        "is still there.",
      );
    } finally {
      for (final left in [fresh, if (target.existsSync()) last]) {
        if (left.existsSync()) left.deleteSync(recursive: true);
      }
    }
  }

  Future<void> _fill(String fresh) async {
    if (macProduct case final product?) {
      await _copyTree(p.join(from, _bundle(product)), p.join(fresh, launches));
      return;
    }
    await _copyTree(from, fresh, contents: true);
    final opens = p.join(fresh, launches);
    if (rename case final old? when old != launches) {
      final built = File(p.join(fresh, old));
      if (built.existsSync()) built.renameSync(opens);
    }
    if (File(opens).existsSync()) return;
    throw CommandException(
      "Flutter left no ${rename ?? launches} in $from, so there is no app to "
      "copy.",
    );
  }

  /// The app bundle [product] in [from], or the only one there.
  String _bundle(String product) {
    final bundles = [
      for (final folder in Directory(from).listSync().whereType<Directory>())
        if (folder.path.endsWith(".app")) p.basename(folder.path),
    ];
    if (bundles.contains(product)) return product;
    if (bundles.length == 1) return bundles.single;
    throw CommandException(
      "Expected $product in $from, found "
      "${bundles.isEmpty ? "no app" : bundles.join(", ")}",
    );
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
  if (result.exitCode == 0) return;
  throw CommandException("Could not copy $from: ${result.stderr}");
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
