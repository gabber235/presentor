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
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";

/// The app of a launcher, built once and run without a window, to draw on the
/// graphics card. `flutter test` cannot do that: its program draws everything
/// with the processor.
///
/// The app is built without the code of a run. Flutter compiles that code and
/// restarts the app with it, which takes seconds where a build takes many more.
/// It is built again only when something else than Dart code changed
/// ([_placeFor]). What a build writes itself ([_ofBuild]) counts as it is after
/// it. Any other file that changed meanwhile asks for a new build.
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
    final sources = _sources();
    final before = [...sources, ..._ofBuild()];
    if (_appIn(_placeFor(before)) case final app?) return app;
    await (await GraphicsCard.find()).close();
    stderr.writeln(
      "Building the app that draws 3D on the graphics card, "
      "${_reasonFor(before)}.",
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
    final after = [...sources, ..._ofBuild()];
    final place = _placeFor(after);
    if (_appIn(place) case final app?) return app;
    final part = Directory("${place.path}.$pid");
    final copy = Directory(p.join(part.path, p.basename(made.path)));
    made._copyTo(copy);
    if (Platform.isMacOS) await _hide(copy);
    part.renameSync(place.path);
    _builtFrom.writeAsStringSync(after.join("\n"));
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
    final build = Directory(p.join(launcher.path, "build", _system));
    final places = [
      if (Platform.isMacOS)
        Directory(p.join(build.path, "Build", "Products", "Debug"))
      else if (build.existsSync())
        for (final processor in build.listSync())
          Directory(
            p.joinAll([
              processor.path,
              ...Platform.isWindows
                  ? const ["runner", "Debug"]
                  : const ["debug", "bundle"],
            ]),
          ),
    ].where((place) => place.existsSync());
    final made = Platform.isMacOS
        ? places
              .expand((place) => place.listSync())
              .whereType<Directory>()
              .where((folder) => folder.path.endsWith(".app"))
        : places;
    return made.firstOrNull ??
        (throw NoCard("the build left no app in ${build.path}"));
  }

  /// The folder of the app as it is built from [files].
  Directory _placeFor(List<String> files) =>
      Directory(p.join(_home.path, _hash(files).substring(0, 12)));

  /// What the last app was built from.
  File get _builtFrom => File(p.join(_home.path, "built_from.txt"));

  /// Why the app has to be built from [files].
  String _reasonFor(List<String> files) {
    const once = "which is needed once";
    if (!_builtFrom.existsSync()) return once;
    final earlier = _builtFrom.readAsLinesSync().toSet();
    final now = files.expand(const LineSplitter().convert).toSet();
    final changed =
        now.difference(earlier).firstOrNull ??
        earlier.difference(now).firstOrNull;
    if (changed == null) return once;
    final path = changed
        .split(" ")
        .reversed
        .skip(2)
        .toList()
        .reversed
        .join(" ");
    return path.isEmpty
        ? "as the packages changed"
        : "as ${p.relative(path, from: launcher.path)} changed";
  }

  /// The packages on this computer, whose files can change.
  Iterable<String> get _packages sync* {
    final config = _packageConfig;
    final read = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
    final packages = read["packages"] as List? ?? const [];
    for (final package in packages.cast<Map>()) {
      final root = package["rootUri"]! as String;
      if (root.startsWith("file:")) continue;
      yield p.normalize(config.parent.uri.resolve(root).toFilePath());
    }
  }

  /// A line for every file that goes into the app, besides the Dart code that a
  /// restart brings and what a build writes ([_ofBuild]).
  List<String> _sources() => [
    for (final package in _packages)
      for (final file in packageSources(package))
        if (!file.path.endsWith(".dart") ||
            p.isWithin(p.join(package, "hook"), file.path))
          file._line,
  ];

  /// What the Dart code of the packages on this computer is now. It is another
  /// text once a file of it changed.
  String get codeVersion => _hash([
    for (final package in _packages)
      for (final file in packageSources(package))
        if (file.path.endsWith(".dart")) file._line,
  ]);

  static String _hash(List<String> lines) =>
      "${sha1.convert(utf8.encode(lines.join("\n")))}";

  /// What goes into the app and is written anew by a build: the list of the
  /// packages, and files of the platform.
  List<String> _ofBuild() => [
    "packages ${sha1.convert(_packageConfig.readAsBytesSync())}",
    for (final package in _packages)
      if (Directory(p.join(package, _system)) case final folder
          when folder.existsSync())
        ...folder._files.map((file) => file._line),
  ];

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
}

extension on File {
  /// What tells whether it changed.
  String get _line {
    final stat = statSync();
    return "$path ${stat.size} ${stat.modified.microsecondsSinceEpoch}";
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
  /// Its files, without those that Flutter makes for one build.
  Iterable<File> get _files sync* {
    for (final entry in listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      if (name.startsWith(".")) continue;
      if (entry is File) yield entry;
      if (entry is! Directory) continue;
      if (!const {"ephemeral", "Pods", "build"}.contains(name)) {
        yield* entry._files;
      }
    }
  }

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
