import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/built_app.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/standalone/app_identity.dart";
import "package:presentor_cli/src/standalone/app_pictures.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_timing/host.dart";
import "package:yaml/yaml.dart";

/// The app `presentor build` builds: a copy of the launcher under
/// `build/standalone/<name>` of the talks folder that depends only on the
/// talks it opens, so no code, picture or sound of another talk gets into
/// it, and that carries their studio sound and the pictures their 3D opens with
/// as assets.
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
  /// sound in a form that plays on [platform] and the [pictures] each opens its
  /// 3D with, by talk id.
  ///
  /// Throws a [CommandException] when it cannot be built.
  Future<void> prepare(
    BuildPlatform platform, {
    Map<String, AppPictures> pictures = const {},
  }) async {
    final missing = [
      if (_hasSpace)
        for (final runner in runnersWithoutSpace(launcher.path))
          if (platform._builds(runner)) runner,
    ];
    if (missing.isNotEmpty) {
      throw CommandException(
        "$name draws in 3D, but ${missing.join(" and ")} of the launcher "
        "cannot yet. Run presentor upgrade.",
      );
    }
    _mirror("", _hasSpace ? const {} : _plainRunners(platform));
    for (final folder in _assets) {
      final old = Directory(p.join(path, folder));
      if (old.existsSync()) old.deleteSync(recursive: true);
    }
    await _gatherSound(p.join(path, soundFolder), platform);
    for (final MapEntry(key: id, value: pictures) in pictures.entries) {
      pictures.writeInto(p.join(path, AppPictures.folder, id));
    }
    File(p.join(path, talksFile)).writeAsStringSync(talksSource(talks));
    File(
      p.join(path, "pubspec.yaml"),
    ).writeAsStringSync(const JsonEncoder.withIndent("  ").convert(_pubspec()));
    final lock = File(p.join(folder.root, "pubspec.lock"));
    if (lock.existsSync()) lock.copySync(p.join(path, "pubspec.lock"));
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
    final entry = File(p.join(work.path, "sound_${pid}_test.dart"))
      ..writeAsStringSync("""
// Generated by `presentor build` for one run.
import "package:${launcher.name}/talks.g.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/standalone.dart";

void main() => testWidgets(
  "gathers the sound of a standalone app",
  (tester) async =>
      gatherSoundFor(talks, ${jsonEncode(request.path).replaceAll(r"$", r"\$")}),
  timeout: Timeout.none,
);
""");
    try {
      await HostProgram.flutter().output([
        "test",
        p.relative(entry.path, from: launcher.path),
      ], launcher.path);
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
  static const _assets = [soundFolder, AppPictures.folder];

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

  /// The runner files of the launcher without what only 3D needs, by their
  /// path in it, with `null` for one that is not needed at all. One of another
  /// platform than [platform] that 3D cannot be taken out of stays as it is,
  /// with what it includes.
  ///
  /// Throws a [CommandException] when that is one of [platform].
  Map<String, Uint8List?> _plainRunners(BuildPlatform platform) {
    final plain = <String, Uint8List?>{};
    var includesHeader = false;
    for (final runner in gpuRunners) {
      final file = File(
        p.join(launcher.path, p.joinAll(p.posix.split(runner))),
      );
      if (!file.existsSync()) continue;
      final source = latin1.decode(file.readAsBytesSync());
      final (:text, :left) = source.withoutSpace(runner);
      if (left == null) {
        plain[runner] = latin1.encode(text);
        continue;
      }
      if (platform._builds(runner)) {
        throw CommandException(
          "$name has no 3D, but ${file.path}:${left.line} "
          "needs it in a way Presentor cannot take out of the app.\n"
          "Write ${left.standsAlone} there on lines of its own, not in a "
          "condition, then build again.",
        );
      }
      includesHeader |= source.includesAmdHeader;
    }
    return {...plain, if (!includesHeader) amdHeader: null};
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
