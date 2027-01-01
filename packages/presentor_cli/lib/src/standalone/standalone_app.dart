import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/standalone/app_identity.dart";
import "package:presentor_cli/src/standalone/app_picture.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/test_start.dart";
import "package:presentor_timing/host.dart";
import "package:yaml/yaml.dart";

/// The app `presentor build` builds: a copy of the launcher under
/// `build/standalone/<name>` of the talks folder that depends only on the
/// talks it opens, so no code, picture or sound of another talk gets into
/// it, and that carries their studio sound and the picture each opens its 3D
/// with as assets.
///
/// The copy is brought up to date on every build and keeps its own `build`
/// folder, so a next build is quick. The launcher itself is not changed.
class StandaloneApp {
  /// The app called [name] of [talks], made from [launcher] in [folder].
  /// With [ownName] the system knows it by that name, else as the launcher.
  StandaloneApp(
    this.folder,
    this.launcher, {
    required this.name,
    required this.talks,
    bool ownName = false,
  }) : _identity = ownName ? AppIdentity.of(name, launcher.path) : null;

  /// The talks folder.
  final TalksFolder folder;

  /// The launcher the app is a copy of.
  final WorkspacePackage launcher;

  /// The name of the app: its talk's id, or the launcher's name.
  final String name;

  /// The talks the app opens.
  final List<Talk> talks;

  final AppIdentity? _identity;

  /// Whether a talk of the app draws in 3D. Without one it gets the plain
  /// runner, also when the launcher has others that do.
  late final bool _hasSpace = talks.any(folder.hasSpace);

  /// The name the system shows for the app, or `null` for the launcher's.
  String? get product => _identity?.product;

  /// The folder of the sound among the app's assets, where the launcher
  /// package looks for it.
  static const soundFolder = "presentor_sound";

  /// The folder of the app.
  String get path => p.join(folder.root, "build", "standalone", name);

  /// Brings the app up to date with the launcher and its talks, with their
  /// sound in a form that plays on [platform] and the picture each opens its 3D
  /// with from [pictures], by talk id. One that is gone by now is left out, as
  /// the app can do without.
  ///
  /// Throws a [CommandException] when it cannot be built.
  Future<void> prepare(
    BuildPlatform platform, {
    Map<String, File> pictures = const {},
  }) async {
    if (_hasSpace) _checkSpace(platform);
    _mirror("", _hasSpace ? const {} : _plainRunners());
    for (final folder in _assets) {
      final old = Directory(p.join(path, folder));
      if (old.existsSync()) old.deleteSync(recursive: true);
    }
    await _gatherSound(p.join(path, soundFolder), platform);
    for (final MapEntry(key: id, value: picture) in pictures.entries) {
      final bytes = picture._bytes;
      if (bytes == null) {
        stdout.writeln(
          "No opening picture for $id. Presentor couldn't read the saved "
          "picture. "
          "$withoutPicture",
        );
        continue;
      }
      File(p.join(path, pictureFolder, "$id.picture"))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
    File(p.join(path, talksFile)).writeAsStringSync(talksSource(talks));
    File(
      p.join(path, "pubspec.yaml"),
    ).writeAsStringSync(const JsonEncoder.withIndent("  ").convert(_pubspec()));
    final lock = File(p.join(folder.root, "pubspec.lock"));
    if (lock.existsSync()) lock.copySync(p.join(path, "pubspec.lock"));
  }

  /// Says so when the runner of [platform] may not draw the 3D of the app.
  ///
  /// Throws a [CommandException] when it surely does not.
  void _checkSpace(BuildPlatform platform) {
    for (final MapEntry(key: runner, value: text) in runnersOf(
      launcher.path,
    ).entries) {
      if (!platform._builds(runner) || text.switchesOnGpu(runner)) continue;
      final file = "${FolderTemplate.launcherFolder}/$runner";
      if (text.replaceAll("\r\n", "\n") == plainRunners[runner]) {
        throw CommandException(
          "Can't build $name with 3D. Flutter GPU is off in `$file`. Run "
          "`presentor upgrade`, then build again.",
        );
      }
      stderr.writeln(
        "Warning: $name may not show 3D. Check `$file`.\n"
        "If the file doesn't already enable Flutter GPU another way, add the "
        "following and build again.\n"
        "${gpuSwitch(runner)}",
      );
    }
  }

  bool get _mayHaveSound =>
      File(folder.libraryFile).existsSync() ||
      talks.any((talk) => talk.listedSounds.isNotEmpty) ||
      talks.any(
        (talk) => talk.readStudio((store) => store.layer.clips.isNotEmpty),
      );

  /// Plays the talks through headless in the launcher, which knows their
  /// decks, to gather what they play into [sound].
  Future<void> _gatherSound(String sound, BuildPlatform platform) async {
    if (!_mayHaveSound) return;
    final work = Directory(p.join(launcher.path, "build", "standalone_sound"))
      ..createSync(recursive: true);
    final report = File(p.join(work.path, "report_$pid.json"));
    final request = File(p.join(work.path, "request_$pid.json"))
      ..writeAsStringSync(
        jsonEncode({
          "folders": {for (final talk in talks) talk.id: talk.package.path},
          "library": folder.libraryFolder,
          "named": {for (final talk in talks) talk.id: talk.listedSounds},
          "out": sound,
          "browsers": platform == BuildPlatform.web,
          "report": report.path,
        }),
      );
    final start = TestStart(launcher.path);
    final entry = File(p.join(work.path, "sound_${pid}_test.dart"))
      ..writeAsStringSync("""
// Generated by `presentor build` for one run.
${TestStart.import}
import "package:${launcher.name}/talks.g.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/standalone.dart";

void main() {
  ${start.sign}
  testWidgets(
    "gathers the sound of a standalone app",
    (tester) async =>
        gatherSoundFor(talks, ${jsonEncode(request.path).replaceAll(r"$", r"\$")}),
    timeout: Timeout.none,
  );
}
""");
    try {
      await start.run(
        () => HostProgram.flutter().output([
          "test",
          p.relative(entry.path, from: launcher.path),
        ], launcher.path),
      );
      final said = (jsonDecode(report.readAsStringSync()) as Map)
          .cast<String, List<Object?>>();
      for (final warning in said["warnings"]!) {
        stderr.writeln("Warning: $warning");
      }
      final problems = said["problems"]!;
      if (problems.isEmpty) return;
      throw CommandException(
        "Not built, since sound of the talk cannot play:\n"
        "${problems.join("\n")}",
      );
    } finally {
      for (final file in [entry, request, report]) {
        if (file.existsSync()) file.deleteSync();
      }
    }
  }

  Map<String, Object?> _pubspec() {
    final own = _yamlOf(launcher.path, "pubspec.yaml");
    final left = {
      for (final talk in folder.talks)
        if (!talks.any((kept) => kept.id == talk.id)) talk.id,
    };
    final dependencies = {
      for (final MapEntry(:key, :value) in _section(
        own,
        "dependencies",
      ).entries)
        if (!left.contains(key)) key: _rebased(value, launcher.path),
      for (final talk in talks) talk.id: {"path": talk.package.path},
    };
    final flutter = _section(own, "flutter");
    return {
      for (final key in ["name", "description", "version", "environment"])
        key: ?own[key],
      "publish_to": "none",
      "dependencies": dependencies,
      "dependency_overrides": _overridesFor(dependencies.keys),
      "flutter": {
        ...flutter,
        "assets": [
          ...?flutter["assets"] as List<Object?>?,
          for (final folder in _assets)
            if (Directory(p.join(path, folder)) case final made
                when made.existsSync())
              for (final file
                  in made.listSync(recursive: true).whereType<File>())
                p.posix.joinAll(p.split(p.relative(file.path, from: path))),
        ],
      },
    };
  }

  /// Where the app finds each package of the workspace, and each one the
  /// workspace overrides, that [direct] and what they depend on need. An
  /// override is a dependency of its own to pub, so one nothing needs would
  /// bring its package, such as another talk, into the app.
  Map<String, Object?> _overridesFor(Iterable<String> direct) {
    if (!folder.isResolved) {
      throw TalksFolderException(
        "The packages of ${folder.root} are not there yet: run flutter pub "
        "get in it.",
      );
    }
    final needed = folder.needed(direct);
    return {
      for (final from in [folder.root, ...folder.packages.map((it) => it.path)])
        for (final file in ["pubspec.yaml", "pubspec_overrides.yaml"])
          for (final MapEntry(:key, :value) in _section(
            _yamlOf(from, file),
            "dependency_overrides",
          ).entries)
            if (needed.contains(key)) key: _rebased(value, from),
      for (final package in folder.packages)
        if (needed.contains(package.name) && package.name != launcher.name)
          package.name: {"path": package.path},
    };
  }

  static Map<String, Object?> _yamlOf(String folder, String name) {
    final file = File(p.join(folder, name));
    if (!file.existsSync()) return const {};
    final yaml = loadYaml(file.readAsStringSync());
    return yaml is YamlMap ? _plain(yaml)! as Map<String, Object?> : const {};
  }

  static Object? _plain(Object? yaml) => switch (yaml) {
    YamlMap() => <String, Object?>{
      for (final MapEntry(:key, :value) in yaml.entries) "$key": _plain(value),
    },
    YamlList() => [for (final value in yaml) _plain(value)],
    _ => yaml,
  };

  static Map<String, Object?> _section(Map<String, Object?> yaml, String key) =>
      yaml[key] as Map<String, Object?>? ?? const {};

  /// The dependency [value] of the package in [from], with an absolute path
  /// when it is one on a folder.
  static Object? _rebased(Object? value, String from) => switch (value) {
    {"path": final String path} => {
      ...value,
      "path": p.normalize(p.join(from, path)),
    },
    _ => value,
  };

  /// The folders of assets that are made for the app.
  static const _assets = [soundFolder, pictureFolder];

  /// What the app writes itself, at its top.
  static const _own = {
    "pubspec.yaml",
    "pubspec.lock",
    "build",
    "test",
    ".dart_tool",
    ..._assets,
  };

  /// What Flutter and the platform tools write next to the sources.
  static const _made = {
    "ephemeral",
    "Pods",
    ".symlinks",
    ".gradle",
    ".flutter-plugins",
    ".flutter-plugins-dependencies",
  };

  /// Makes the app's folder [below] hold what the launcher's holds, but for
  /// what is made in either, with the app's own identity. The files in [own],
  /// by their path in the app, hold that instead, and those of `null` are left
  /// out.
  void _mirror(String below, Map<String, Uint8List?> own) {
    final from = Directory(p.join(launcher.path, below));
    final to = Directory(p.join(path, below))..createSync(recursive: true);
    bool kept(FileSystemEntity entity) {
      final name = p.basename(entity.path);
      return !_made.contains(name) && !(below.isEmpty && _own.contains(name));
    }

    final names = <String>{};
    for (final entity in from.listSync().where(kept)) {
      final name = p.basename(entity.path);
      final inside = p.posix.joinAll([...p.split(below), name]);
      if (own.containsKey(inside) && own[inside] == null) continue;
      names.add(name);
      final target = p.join(to.path, name);
      switch (entity) {
        case Directory():
          _mirror(p.join(below, name), own);
        case File():
          final file = File(target);
          final source = entity.readAsBytesSync();
          final plain = own[inside] ?? source;
          final bytes = _identity?.applied(p.join(below, name), plain) ?? plain;
          if (file.existsSync() && _same(file.readAsBytesSync(), bytes)) {
            continue;
          }
          entity.copySync(target);
          if (!identical(bytes, source)) file.writeAsBytesSync(bytes);
        default:
      }
    }
    for (final entity in to.listSync().where(kept)) {
      if (names.contains(p.basename(entity.path))) continue;
      entity.deleteSync(recursive: true);
    }
  }

  /// The plain runner files for those of the launcher that are as Presentor
  /// writes them for 3D, by their path in it, with `null` for the header that
  /// nothing names then. One that a person changed stays as it is, also where it
  /// has what only 3D needs: what it means is not for a build to guess.
  Map<String, Uint8List?> _plainRunners() {
    final plain = {
      for (final MapEntry(key: runner, value: text) in runnersOf(
        launcher.path,
      ).entries)
        if (text.isAsWritten(runner))
          runner: utf8.encode(plainRunners[runner]!),
    };
    final isNeeded =
        !plain.containsKey(linuxRunner) ||
        needsAmdHeader(launcher.path, withoutRunner: true);
    return {...plain, if (!isNeeded) amdHeader: null};
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }
}

extension on BuildPlatform {
  /// Whether an app for this platform is built with the runner file at [path]
  /// in the launcher.
  bool _builds(String path) => path.startsWith("$name/");
}

extension on File {
  /// What it holds, or null when it cannot be read.
  Uint8List? get _bytes {
    try {
      return readAsBytesSync();
    } on FileSystemException {
      return null;
    }
  }
}
