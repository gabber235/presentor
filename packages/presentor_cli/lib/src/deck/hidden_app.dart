import "dart:async";
import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck/open_app.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/host.dart";

/// The app of a launcher, built once and run without a window, to draw on the
/// graphics card. `flutter test` cannot do that: its program draws everything
/// with the processor.
///
/// The app is built without the code of a run. Flutter compiles that code and
/// restarts the app with it, which takes seconds where a build takes many more.
/// It is built again only when something else than Dart code changed
/// ([_place]). A build writes files of the platform itself, so those count as
/// they are after it. Any other that changed meanwhile asks for a new build.
class HiddenApp {
  /// The app of [launcher].
  HiddenApp(this.launcher);

  /// The package that the app is built from.
  final WorkspacePackage launcher;

  static final _system = Platform.operatingSystem;

  Directory get _home =>
      Directory(p.join(launcher.path, "build", "deck_app"))
        ..createSync(recursive: true);

  /// The app, built when it has to be.
  ///
  /// Throws a [NoCard] when it cannot be built.
  Future<BuiltApp> built() => TestStart(launcher.path).run(_built);

  Future<BuiltApp> _built() async {
    if (!Directory(p.join(launcher.path, _system)).existsSync()) {
      throw NoCard("the launcher has no $_system folder to build an app from");
    }
    if (_appIn(_place) case final app?) return app;
    final sources = _sources();
    await (await GraphicsCard.find()).close();
    stderr.writeln(
      "Building the app that draws 3D on the graphics card. That is needed once, "
      "and again after a change to more than Dart code.",
    );
    final main = File(p.join(_home.path, "empty.dart"))
      ..writeAsStringSync("void main() {}\n");
    final result = await HostProgram.flutter().run([
      ...["build", _system, "--debug", "--target", main.path],
    ], folder: launcher.path);
    if (result.exitCode != 0) {
      final log = File(p.join(_home.path, "build.log"))
        ..writeAsStringSync("${result.stdout}\n${result.stderr}");
      throw NoCard("the app did not build, see ${log.path}");
    }
    final made = _made();
    for (final old in _home.listSync().whereType<Directory>()) {
      if (await KeptApp.closeAll(old) == 0) old._deleteIfFree();
    }
    final name = _nameOf([...sources, ..._files(ofPlatform: true)]);
    final place = Directory(p.join(_home.path, name));
    final part = Directory("${place.path}.$pid");
    final copy = Directory(p.join(part.path, p.basename(made.path)));
    made._copyTo(copy);
    if (Platform.isMacOS) await _hide(copy);
    part.renameSync(place.path);
    return _appIn(place) ?? (throw NoCard("there is no app in ${made.path}"));
  }

  /// Makes the Mac app [bundle] one that only works in the background: it has no
  /// icon in the Dock and never comes to the front, also not when `flutter run`
  /// opens it.
  Future<void> _hide(Directory bundle) async {
    final about = p.join(bundle.path, "Contents", "Info.plist");
    for (final (program, arguments) in [
      ("plutil", ["-replace", "LSBackgroundOnly", "-bool", "YES", about]),
      (
        "codesign",
        [
          ...["--force", "--sign", "-"],
          ...["--preserve-metadata=entitlements", bundle.path],
        ],
      ),
    ]) {
      final result = await Process.run(program, arguments);
      if (result.exitCode == 0) continue;
      throw NoCard("$program could not hide the app: ${result.stderr}");
    }
  }

  /// Ends the apps of this launcher that wait for a next run ([KeptApp]), and
  /// returns how many others are still drawing.
  Future<int> close() async {
    var busy = 0;
    for (final place in _home.listSync().whereType<Directory>()) {
      busy += await KeptApp.closeAll(place);
    }
    return busy;
  }

  BuiltApp? _appIn(Directory place) {
    if (!place.existsSync()) return null;
    final app = place
        .listSync()
        .whereType<Directory>()
        .where((folder) => p.basename(folder.path) != KeptApp.open)
        .firstOrNull;
    if (app == null) return null;
    final contents = p.join(app.path, "Contents");
    final program =
        Directory(Platform.isMacOS ? p.join(contents, "MacOS") : app.path)
            .listSync()
            .whereType<File>()
            .where(
              (file) =>
                  p.extension(file.path) == (Platform.isWindows ? ".exe" : ""),
            )
            .firstOrNull;
    if (program == null) return null;
    return BuiltApp._(
      place: place,
      launcher: launcher.path,
      program: Platform.isMacOS ? app.path : program.path,
      assets: p.joinAll([
        if (Platform.isMacOS) ...[
          ...[contents, "Frameworks", "App.framework", "Resources"],
        ] else ...[
          ...[app.path, "data"],
        ],
        "flutter_assets",
      ]),
      name: p.basenameWithoutExtension(program.path),
    );
  }

  /// Where Flutter put the app it built.
  Directory _made() {
    final build = p.join(launcher.path, "build", _system);
    if (Platform.isMacOS) {
      return Directory(p.join(build, "Build", "Products", "Debug"))
          .listSync()
          .whereType<Directory>()
          .firstWhere((folder) => folder.path.endsWith(".app"));
    }
    final below = Platform.isWindows
        ? p.join("runner", "Debug")
        : p.join("debug", "bundle");
    return Directory(build)
        .listSync()
        .map((processor) => Directory(p.join(processor.path, below)))
        .firstWhere((folder) => folder.existsSync());
  }

  /// The folder of the app as it is built from the files as they are now.
  Directory get _place => Directory(
    p.join(_home.path, _nameOf([..._sources(), ..._files(ofPlatform: true)])),
  );

  static String _nameOf(Iterable<String> lines) =>
      sha1.convert(utf8.encode(lines.join("\n"))).toString().substring(0, 12);

  /// Stands for everything that goes into the app besides the Dart code that a
  /// restart brings and the files of its platform: the packages, their files
  /// that are not Dart, and the code that runs while it is built.
  List<String> _sources() => [
    "${jsonDecode(_packageConfig.readAsStringSync())}",
    ..._files(ofPlatform: false),
  ];

  /// A line for every file of a package on this computer that goes into the app
  /// and belongs to a platform or not ([ofPlatform]).
  Iterable<String> _files({required bool ofPlatform}) sync* {
    final config = _packageConfig;
    final read = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
    for (final package in (read["packages"]! as List).cast<Map>()) {
      final root = package["rootUri"]! as String;
      if (root.startsWith("file:")) continue;
      final path = p.normalize(config.parent.uri.resolve(root).toFilePath());
      if (!ofPlatform) {
        yield* _filesIn(Directory(path));
        continue;
      }
      final platform = Directory(p.join(path, _system));
      if (platform.existsSync()) yield* _filesIn(platform);
    }
  }

  File get _packageConfig {
    for (
      var folder = launcher.path;
      folder != p.dirname(folder);
      folder = p.dirname(folder)
    ) {
      final config = File(p.join(folder, ".dart_tool", "package_config.json"));
      if (config.existsSync()) return config;
    }
    throw const NoCard("the packages are not there yet; run pub get");
  }

  static const _besides = {
    ...{"android", "ios", "web", "linux", "macos", "windows"},
    ...{"build", "ephemeral", "Pods", "test", "doc", "flutter_scene_generated"},
  };

  Iterable<String> _filesIn(Directory folder) sync* {
    for (final entry in folder.listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      if (name.startsWith(".")) continue;
      if (entry is Directory) {
        if (!_besides.contains(name)) yield* _filesIn(entry);
        continue;
      }
      final runsInBuild = p.basename(folder.path) == "hook";
      if (name.endsWith(".dart") && !runsInBuild) continue;
      final stat = entry.statSync();
      yield "${entry.path} ${stat.size} ${stat.modified.microsecondsSinceEpoch}";
    }
  }
}

/// An app that [HiddenApp.built] made.
class BuiltApp {
  const BuiltApp._({
    required this.place,
    required String launcher,
    required String program,
    required String assets,
    required String name,
  }) : _launcher = launcher,
       _program = program,
       _assets = assets,
       _name = name;

  /// The app that [toJson] gave.
  BuiltApp.fromJson(Map<String, Object?> json)
    : this._(
        place: Directory(json["place"]! as String),
        launcher: json["launcher"]! as String,
        program: json["program"]! as String,
        assets: json["assets"]! as String,
        name: json["name"]! as String,
      );

  /// The folder that it has to itself.
  final Directory place;

  final String _launcher;
  final String _program;
  final String _assets;
  final String _name;

  /// It as JSON, as [BuiltApp.fromJson] reads it.
  Map<String, Object?> toJson() => {
    "place": place.path,
    "launcher": _launcher,
    "program": _program,
    "assets": _assets,
    "name": _name,
  };

  /// Opens the app on [card] with the Dart file [main] to run.
  ///
  /// The app gets the variables of `flutter test`, by which Flutter and
  /// Presentor show a slide as they do there.
  Future<OpenApp> open(File main, {required GraphicsCard card}) async {
    final flutter = HostProgram.flutter();
    return OpenApp(
      await Process.start(
        flutter.executable,
        [
          ...flutter.leading,
          ...["run", "--machine", "-d", HiddenApp._system, "--no-pub"],
          ...["--use-test-fonts", "--use-application-binary", _program],
          ...["--target", main.path, ...spaceTestFlags],
        ],
        workingDirectory: _launcher,
        environment: {
          ...flutter.environment,
          ...card.environment,
          "FLUTTER_TEST": "true",
          "UNIT_TEST_ASSETS": _assets,
          "APP_NAME": _name,
        },
        runInShell: flutter.runInShell,
      ),
    );
  }

  /// Keeps what was [said] when it did not start.
  File log(String said) =>
      File(p.join(place.parent.path, "start.log"))..writeAsStringSync(said);
}

extension on Directory {
  void _copyTo(Directory target) {
    target.createSync(recursive: true);
    for (final entry in listSync(followLinks: false)) {
      final to = p.join(target.path, p.basename(entry.path));
      switch (entry) {
        case Link():
          Link(to).createSync(entry.targetSync());
        case Directory():
          entry._copyTo(Directory(to));
        case File():
          entry.copySync(to);
      }
    }
  }

  /// Removes it, unless an app that still runs from it is in the way.
  void _deleteIfFree() {
    try {
      deleteSync(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}
