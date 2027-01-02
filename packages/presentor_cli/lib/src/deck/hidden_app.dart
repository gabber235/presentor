import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck/kept_home.dart";
import "package:presentor_cli/src/deck/open_app.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The app of a launcher, built once and run without a window, to draw on the
/// graphics card. `flutter test` cannot do that: its program draws everything
/// with the processor.
///
/// The app is built and started without the code of a run ([_noCode]). Flutter
/// compiles that code and restarts the app with it, which takes seconds where a
/// build takes many more.
/// It is built again only when something else than Dart code changed
/// ([_placeFor]). The packages are fetched before it, as the files of new ones
/// count too. What a build writes itself ([_ofBuild]) counts as it is after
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

  /// As many open apps as [count]. The app is built when it has to be.
  ///
  /// Throws a [NoCard] when there is none.
  Future<List<KeptApp>> open(int count) async {
    try {
      return await _alone(() async {
        final built = await _built();
        final apps = <KeptApp>[];
        try {
          while (apps.length < count) {
            apps.add(await KeptApp.of(built));
          }
        } on Object {
          for (final app in apps) {
            app.leave();
          }
          rethrow;
        }
        return apps;
      });
    } on FileSystemException catch (error) {
      throw NoCard("the app cannot be kept on this disk: $error");
    }
  }

  /// Runs [body] while no other command builds, opens or closes an app of this
  /// launcher.
  Future<T> _alone<T>(Future<T> Function() body) =>
      TestStart(launcher.path).alone(body);

  Future<BuiltApp> _built() async {
    if (!Directory(p.join(launcher.path, _system)).existsSync()) {
      throw NoCard("the launcher has no $_system folder to build an app from");
    }
    final before = [...sources(), ..._ofBuild()];
    if (_appIn(_placeFor(before)) case final app?) return app;
    await (await GraphicsCard.find()).close();
    stderr.writeln(
      "Building the app that draws 3D on the graphics card, "
      "${_reasonFor(before)}.",
    );
    final main = File(p.join(_home.path, "empty.dart"))
      ..writeAsStringSync(_noCode);
    await _flutter(["pub", "get"]);
    final read = sources();
    await _flutter([
      ...["build", _system, "--debug", "--no-pub", "--target", main.path],
    ]);
    final made = _made();
    for (final old in _places) {
      final left = await KeptApp.closeAll(old);
      if (left.drawing + left.stuck == 0 && KeptHome.clear(old)) {
        old._deleteIfFree();
      }
    }
    final after = [...read, ..._ofBuild()];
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

  /// Runs Flutter with [arguments] for the launcher.
  ///
  /// Throws a [NoCard] when that fails.
  Future<void> _flutter(List<String> arguments) async {
    final flutter = HostProgram.flutter();
    final result = await flutter.found(
      () => flutter.run(arguments, folder: launcher.path),
    );
    if (result.exitCode == 0) return;
    final log = File(p.join(_home.path, "build.log"))
      ..writeAsStringSync("${result.stdout}\n${result.stderr}");
    throw NoCard("the app did not build, see ${log.path}");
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
      final ProcessResult result;
      try {
        result = await Process.run(program, arguments);
      } on ProcessException {
        throw NoCard("hiding the app takes $program, which is not there");
      }
      if (result.exitCode == 0) continue;
      throw NoCard("$program could not hide the app: ${result.stderr}");
    }
  }

  /// Ends the apps of this launcher that wait for a next run ([KeptApp]), and
  /// says how many are left.
  Future<LeftApps> close() => _alone(() async {
    var (drawing, stuck) = (0, 0);
    for (final place in _places) {
      final left = await KeptApp.closeAll(place);
      drawing += left.drawing;
      stuck += left.stuck;
    }
    return (drawing: drawing, stuck: stuck);
  });

  BuiltApp? _appIn(Directory place) {
    if (!place.existsSync()) return null;
    final app = place
        .listSync()
        .whereType<Directory>()
        .where((folder) => !KeptHome.isAll(folder))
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

  /// The folders with an app, by the names that [_placeFor] and a build that was
  /// stopped halfway give them. Anything else in there is not ours.
  Iterable<Directory> get _places => _home
      .listSync(followLinks: false)
      .whereType<Directory>()
      .where((folder) => _placeName.hasMatch(p.basename(folder.path)));

  static final _placeName = RegExp(r"^[0-9a-f]{12}(\.\d+)?$");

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
    final path = changed.substring(0, max(0, changed.lastIndexOf(" ")));
    return path == _packages
        ? "as the packages changed"
        : "as ${p.relative(path, from: launcher.path)} changed";
  }

  /// The name of the list of packages between the files that an app is built
  /// from.
  static const _packages = "packages";

  /// The folders of the packages whose files can change.
  Iterable<String> get _local =>
      localPackages(_packageConfig.parent.parent.path);

  /// A line for every file that goes into the app, besides the Dart code that a
  /// restart brings and what a build writes ([_ofBuild]).
  List<String> sources() => [
    for (final package in _local)
      for (final file in packageSources(package))
        if (!file.path.endsWith(".dart") ||
            p.isWithin(p.join(package, "hook"), file.path))
          file._line,
  ];

  static String _hash(List<String> lines) =>
      "${sha1.convert(utf8.encode(lines.join("\n")))}";

  /// What goes into the app and is written anew by a build: the list of the
  /// packages, and files of the platform.
  List<String> _ofBuild() => [
    "$_packages ${_packageConfig._digest}",
    for (final package in _local)
      if (Directory(p.join(package, _system)) case final folder
          when folder.existsSync())
        ...folder._files.map((file) => file._line),
  ];

  File get _packageConfig =>
      _packageConfigOf(launcher.path) ??
      (throw const NoCard("the packages are not there yet; run pub get"));
}

/// The list of the packages that the package in [launcher] uses.
File? _packageConfigOf(String launcher) {
  for (
    var folder = launcher;
    folder != p.dirname(folder);
    folder = p.dirname(folder)
  ) {
    final config = File(p.join(folder, ".dart_tool", "package_config.json"));
    if (config.existsSync()) return config;
  }
  return null;
}

extension on File {
  /// What stands for what is in it. Its time and size do not, as another file
  /// that is put in its place can have the same.
  String get _digest => "${sha1.convert(readAsBytesSync())}";

  /// What tells whether it changed.
  String get _line => "$path $_digest";
}

/// A program that does nothing, and ends once its folder is gone.
const _noCode =
    """
import "dart:async";
import "dart:io";

void main() {
  final home = Platform.environment["${FilmProgress.home}"];
  if (home == null) return;
  Timer.periodic(const Duration(seconds: 2), (_) {
    if (!Directory(home).existsSync()) exit(0);
  });
}
""";

/// An app that [HiddenApp.open] draws with.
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

  /// Where pub put the packages that it downloaded for it, or null when its list
  /// of packages does not say.
  Directory? get cache => switch (jsonDecode(
    _packageConfigOf(_launcher)?.readAsStringSync() ?? "{}",
  )) {
    {"pubCache": final String cache} => Directory.fromUri(Uri.parse(cache)),
    _ => null,
  };

  /// It as JSON, as [BuiltApp.fromJson] reads it.
  Map<String, Object?> toJson() => {
    "place": place.path,
    "launcher": _launcher,
    "program": _program,
    "assets": _assets,
    "name": _name,
  };

  /// Opens the app on [card]. It does nothing until the Dart file [main], which
  /// this makes, holds other code and the app restarts ([OpenApp.restart]).
  ///
  /// Flutter starts an app while it compiles the code for it, and leaves the app
  /// running when that is wrong. So it never starts one with code of a talk.
  ///
  /// The app gets the variables of `flutter test`, by which Flutter and
  /// Presentor show a slide as they do there.
  Future<OpenApp> open(File main, {required GraphicsCard card}) async {
    final flutter = HostProgram.flutter();
    main.writeAsStringSync(_noCode);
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
          FilmProgress.home: main.parent.path,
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
