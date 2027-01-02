import "dart:async";
import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What came of a run of a [HiddenApp]: whether it [succeeded], and all it and
/// Flutter [said].
typedef HiddenRun = ({bool succeeded, String said});

/// The app of a launcher, built once and run without a window, to draw on the
/// graphics card. `flutter test` cannot do that: its program draws everything
/// with the processor.
///
/// The app is built without the code of a run. Flutter compiles that code and
/// restarts the app with it, which takes seconds where a build takes many more.
/// It is built again only when something else than Dart code changed
/// ([_state]).
class HiddenApp {
  /// The app of [launcher]. With [isPinned] its packages stay as they are.
  HiddenApp(this.launcher, {this.isPinned = false});

  /// The package that the app is built from.
  final WorkspacePackage launcher;

  /// Whether Flutter must not resolve the packages again.
  final bool isPinned;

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
    final state = _state();
    final place = Directory(p.join(_home.path, state));
    if (BuiltApp._in(place) case final app?) return app;
    final main = File(p.join(_home.path, "empty.dart"))
      ..writeAsStringSync("void main() {}\n");
    final result = await HostProgram.flutter().run([
      ...["build", _system, "--debug", if (isPinned) "--no-pub"],
      ...["--target", main.path],
    ], folder: launcher.path);
    if (result.exitCode != 0) {
      final log = File(p.join(_home.path, "build.log"))
        ..writeAsStringSync("${result.stdout}\n${result.stderr}");
      throw NoCard("the app did not build, see ${log.path}");
    }
    final made = _made();
    for (final old in _home.listSync().whereType<Directory>()) {
      old._deleteIfFree();
    }
    final part = Directory("${place.path}.$pid");
    made._copyTo(part);
    part.renameSync(place.path);
    return BuiltApp._in(place) ??
        (throw NoCard("there is no app in ${made.path}"));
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

  /// Stands for everything that goes into the app besides the Dart code that a
  /// restart brings: the packages, their files that are not Dart, and the code
  /// that runs while it is built.
  String _state() {
    final config = File(
      _packageConfig ??
          (throw const NoCard("the packages are not there yet; run pub get")),
    );
    final read = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
    final lines = <String>["$read"];
    final folder = config.parent.uri;
    for (final package in (read["packages"]! as List).cast<Map>()) {
      final root = package["rootUri"]! as String;
      if (root.startsWith("file:")) continue;
      final path = p.normalize(folder.resolve(root).toFilePath());
      lines.addAll(_filesOf(Directory(path)));
    }
    return sha1
        .convert(utf8.encode(lines.join("\n")))
        .toString()
        .substring(0, 12);
  }

  String? get _packageConfig {
    for (
      var folder = launcher.path;
      folder != p.dirname(folder);
      folder = p.dirname(folder)
    ) {
      final config = p.join(folder, ".dart_tool", "package_config.json");
      if (File(config).existsSync()) return config;
    }
    return null;
  }

  static const _besides = {
    ...{"android", "ios", "web", "linux", "macos", "windows"},
    ...{"build", "ephemeral", "test", "doc", "flutter_scene_generated"},
  };

  Iterable<String> _filesOf(Directory folder) sync* {
    for (final entry in folder.listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      if (name.startsWith(".")) continue;
      if (entry is Directory) {
        if (_besides.contains(name) && name != _system) continue;
        yield* _filesOf(entry);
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
  BuiltApp._(this._folder, this._program, this._assets, this._name);

  static BuiltApp? _in(Directory place) {
    if (!place.existsSync()) return null;
    final folder = Platform.isMacOS
        ? p.join(place.path, "Contents", "MacOS")
        : place.path;
    final program = Directory(folder).listSync().whereType<File>().where(
      (file) => Platform.isWindows
          ? file.path.endsWith(".exe")
          : p.extension(file.path).isEmpty,
    );
    if (program.isEmpty) return null;
    return BuiltApp._(
      place.parent.path,
      Platform.isMacOS ? place.path : program.first.path,
      Platform.isMacOS
          ? p.joinAll([
              ...[place.path, "Contents", "Frameworks", "App.framework"],
              ...["Resources", "flutter_assets"],
            ])
          : p.join(place.path, "data", "flutter_assets"),
      p.basenameWithoutExtension(program.first.path),
    );
  }

  final String _folder;
  final String _program;
  final String _assets;
  final String _name;

  /// Runs the Dart file [main] in [launcher] on [card] until [isDone].
  ///
  /// The app gets the variables of `flutter test`, by which Flutter and
  /// Presentor show a slide as they do there.
  ///
  /// Throws a [NoCard] when the app does not start.
  Future<HiddenRun> run(
    File main, {
    required WorkspacePackage launcher,
    required GraphicsCard card,
    required bool? Function() isDone,
  }) async {
    final flutter = HostProgram.flutter();
    final process = await Process.start(
      flutter.executable,
      [
        ...flutter.leading,
        ...["run", "--machine", "-d", HiddenApp._system, "--no-pub"],
        ...["--use-test-fonts", "--use-application-binary", _program],
        ...["--target", main.path],
      ],
      workingDirectory: launcher.path,
      environment: {
        ...flutter.environment,
        ...card.environment,
        "FLUTTER_TEST": "true",
        "UNIT_TEST_ASSETS": _assets,
        "APP_NAME": _name,
      },
      runInShell: flutter.runInShell,
    );
    final talk = _Talk(process);
    try {
      final app = await talk.started;
      if (app == null && !DeckFailure.isInCode(talk.said)) {
        final log = File(p.join(_folder, "start.log"))
          ..writeAsStringSync(talk.said);
        throw NoCard("the app did not start, see ${log.path}");
      }
      if (app == null || !await talk.restart(app)) {
        return (succeeded: false, said: talk.said);
      }
      while (true) {
        if (isDone() case final succeeded?) {
          return (succeeded: succeeded, said: talk.said);
        }
        if (talk.hasEnded) return (succeeded: false, said: talk.said);
        await Future<void>.delayed(20.ms);
      }
    } finally {
      await talk.end();
    }
  }
}

/// What is said to and by `flutter run --machine`.
class _Talk {
  _Talk(this._process) {
    for (final stream in [_process.stdout, _process.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_hear);
    }
    _process.exitCode.then((_) => _stop()).ignore();
  }

  final Process _process;
  final _said = <String>[];
  final _started = Completer<String?>();
  final _answer = Completer<bool>();
  String? _app;

  bool hasEnded = false;

  /// The app, or null when it ended before it started.
  Future<String?> get started => _started.future;

  String get said => _said.join("\n");

  void _stop() {
    hasEnded = true;
    if (!_started.isCompleted) _started.complete(null);
    if (!_answer.isCompleted) _answer.complete(false);
  }

  void _hear(String line) {
    final List<Object?> messages;
    try {
      messages = switch (line.startsWith("[{") ? jsonDecode(line) : null) {
        final List<Object?> read => read,
        _ => const [],
      };
    } on FormatException {
      _said.add(line);
      return;
    }
    if (messages.isEmpty) _said.add(line);
    for (final message in messages) {
      switch (message) {
        case {"event": "app.started", "params": {"appId": final String app}}:
          _app = app;
          if (!_started.isCompleted) _started.complete(app);
        case {"event": "app.stop", "params": final Map<Object?, Object?> told}:
          if (told["error"] case final error?) _said.add("$error");
          _stop();
        case {"event": _, "params": {"log": final String log}}:
          _said.add(log);
        case {"event": _, "params": {"message": final String text}}:
          _said.add(text);
        case {"id": 1, "result": {"code": final int code}}:
          if (!_answer.isCompleted) _answer.complete(code == 0);
        case {"id": 1, "error": final Object error}:
          _said.add("$error");
          if (!_answer.isCompleted) _answer.complete(false);
      }
    }
  }

  void _ask(int id, String method, Map<String, Object?> params) =>
      _process.stdin.writeln(
        jsonEncode([
          {"id": id, "method": method, "params": params},
        ]),
      );

  Future<bool> restart(String app) {
    _ask(1, "app.restart", {"appId": app, "fullRestart": true, "pause": false});
    return _answer.future;
  }

  Future<void> end() async {
    if (_app case final app? when !hasEnded)
      _ask(2, "app.stop", {"appId": app});
    await _process.stdin.close().catchError((_) {});
    await _process.exitCode.timeout(
      10.seconds,
      onTimeout: () {
        _process.kill();
        return 0;
      },
    );
  }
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
