import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/code_file.dart";
import "package:presentor_cli/src/dart_directives.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What a talk is made of, by what is in every file it can be made of: its
/// code and that of the packages it uses, pictures, fonts, shaders, settings,
/// sounds, Presentor and Flutter.
///
/// Two talks with the same inputs show the same, so `presentor check` skips
/// what it checked before. Everything that cannot be told apart for sure counts
/// as different.
class TalkInputs {
  const TalkInputs._({
    required this.deck,
    required this.code,
    required this.shared,
    required this.settings,
    required Map<String, _ReadFile> read,
  }) : _read = read;

  /// Reads the inputs of [talk] in [folder], or null when pub has not resolved
  /// the folder, or Flutter's own version cannot be told.
  ///
  /// A file that was not written since this run read it [before] is not read
  /// again.
  static TalkInputs? of(TalksFolder folder, Talk talk, {TalkInputs? before}) {
    final config = _PackageConfig.in_(folder.root);
    if (config == null || !folder.isResolved) return null;
    final shared = <String, String>{"flutter": config.flutter};
    final audio = <String, String>{};
    final code = <String, CodeFile>{};
    final read = <String, _ReadFile>{};
    final talkPackages = folder.needed([talk.id]);
    for (final name in {...talkPackages, ..._checkedWith}) {
      final root = config.roots[name];
      if (root == null) {
        shared["package $name"] = "missing";
        continue;
      }
      if (config.isFixed(root)) {
        shared["package $name"] = root;
        continue;
      }
      for (final file in _filesOf(Directory(root))) {
        final inPackage = p.posix.joinAll(
          p.split(p.relative(file.path, from: root)),
        );
        final stat = file.statSync();
        final known = before?._read[file.path];
        final isCode =
            talkPackages.contains(name) &&
            inPackage.startsWith("lib/") &&
            inPackage.endsWith(".dart");
        final (:digest, code: cut, stat: _) = read[file.path] =
            known != null && known.stat._isSameAs(stat)
            ? known
            : _readFile(
                file,
                stat,
                target: isCode
                    ? (uri) => _target(uri, of: name, at: inPackage)
                    : null,
              );
        if (cut != null) {
          code["$name/${inPackage.substring(4)}"] = cut;
        } else if (name == talk.id && inPackage.startsWith(_audio)) {
          audio[inPackage] = digest;
        } else {
          shared["$name/$inPackage"] = digest;
        }
      }
    }
    final library = File(folder.libraryFile);
    return TalkInputs._(
      deck: talk.deck,
      code: code,
      shared: shared,
      read: read,
      settings: _digestOf({
        "studio": talk.readStudio(
          (store) => [
            store.layer.toJson(),
            store.conflicts.length,
            store.broken.length,
          ],
        ),
        "audio": audio,
        if (library.existsSync())
          "library": "${md5.convert(library.readAsBytesSync())}",
      }),
    );
  }

  /// Reads [file], which [target] finds the files it names for when it is code.
  static _ReadFile _readFile(
    File file,
    FileStat stat, {
    required String? Function(String uri)? target,
  }) {
    final bytes = file.readAsBytesSync();
    final digest = "${md5.convert(bytes)}";
    if (target == null) return (digest: digest, code: null, stat: stat);
    final source = utf8.decode(bytes, allowMalformed: true);
    final uris = directiveUris(source);
    final names = {
      for (final uri in uris ?? const <String>[]) uri: ?target(uri),
    };
    return (
      digest: digest,
      code: CodeFile.read(
        source,
        digest: digest,
        uses: uris == null ? null : names.values.toSet(),
        names: names,
      ),
      stat: stat,
    );
  }

  /// The name of the file they are in for the side that knows the slides.
  static const file = "inputs.json";

  /// Where the audio is that the studio file places. No slide shows it.
  static const _audio = "${StudioSound.folder}/";

  /// The packages that do the checking.
  static const _checkedWith = {
    "presentor_cli",
    "presentor_test",
    "presentor_timing",
    "presentor_studio",
  };

  /// The name of the talk's `Deck` in its code.
  final String deck;

  /// Every Dart file, by its package and its place in it.
  final Map<String, CodeFile> code;

  /// What stands for everything else that every slide may show, by what it is.
  final Map<String, String> shared;

  /// Every file as it was read, by its path.
  final Map<String, _ReadFile> _read;

  /// What stands for what the studio file and the sound library hold.
  final String settings;

  /// What stands for all of it.
  String get digest => _digestOf({
    "code": {for (final file in code.entries) file.key: file.value.digest},
    "shared": shared,
    "settings": settings,
  });

  /// The inputs as JSON, for the side that knows the slides.
  Map<String, Object?> toJson() => {
    "deck": deck,
    "code": {for (final file in code.entries) file.key: file.value.toJson()},
    "shared": shared,
  };

  static String _digestOf(Map<String, Object?> what) =>
      "${md5.convert(utf8.encode(jsonEncode(what)))}";

  /// The file [uri] names in the file [at] of the package [of], or null when it
  /// is in no package, such as a library of Dart itself.
  static String? _target(String uri, {required String of, required String at}) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null) return null;
    if (parsed.scheme == "package") return parsed.path;
    if (parsed.hasScheme) return null;
    final inPackage = p.posix.normalize(
      p.posix.join(p.posix.dirname(at), parsed.path),
    );
    return inPackage.startsWith("lib/")
        ? "$of/${inPackage.substring(4)}"
        : "$of/../$inPackage";
  }

  /// The files of the package at [root] that it can show, in order, without the
  /// packages below it.
  static List<File> _filesOf(Directory root) {
    final files = <File>[];
    void look(Directory folder, {required bool isRoot}) {
      for (final entity in folder.listSync()) {
        final name = p.basename(entity.path);
        if (name.startsWith(".")) continue;
        if (entity is Directory) {
          if (isRoot && _aside.contains(name)) continue;
          if (File(p.join(entity.path, "pubspec.yaml")).existsSync()) continue;
          look(entity, isRoot: false);
        }
        if (entity is! File || _isAside(name)) continue;
        files.add(entity);
      }
    }

    look(root, isRoot: true);
    return files..sort((a, b) => a.path.compareTo(b.path));
  }

  /// The folders of a package that no slide shows, and the one that a build
  /// makes of the shaders of the package, which count themselves.
  static const _aside = {
    "flutter_scene_generated",
    ...{"build", "test", "integration_test", "tool", "bin", "example", "doc"},
    ...{"android", "ios", "linux", "macos", "windows", "web"},
  };

  static bool _isAside(String name) =>
      name.endsWith(".md") ||
      name == RehearsalHistory.file ||
      name.startsWith(StudioStore.file);
}

/// A file as it was read, cut into what it declares when it is code.
typedef _ReadFile = ({String digest, CodeFile? code, FileStat stat});

extension on FileStat {
  bool _isSameAs(FileStat other) =>
      modified == other.modified &&
      changed == other.changed &&
      size == other.size;
}

class _PackageConfig {
  const _PackageConfig(this.roots, this.fixed, this.flutter);

  static _PackageConfig? in_(String folder) {
    final file = File(p.join(folder, ".dart_tool", "package_config.json"));
    if (!file.existsSync()) return null;
    final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final flutterRoot = _pathOf(json["flutterRoot"], file);
    final flutter = flutterRoot == null ? null : _versionOf(flutterRoot);
    if (flutterRoot == null || flutter == null) return null;
    return _PackageConfig(
      {
        for (final package in (json["packages"]! as List).cast<Map>())
          "${package["name"]}": ?_pathOf(package["rootUri"], file),
      },
      [flutterRoot, ?_pathOf(json["pubCache"], file)],
      flutter,
    );
  }

  static String? _pathOf(Object? uri, File from) => uri is! String
      ? null
      : p.normalize(p.fromUri(from.absolute.uri.resolve(uri)));

  /// What stands for the Flutter at [root], with its engine.
  static String? _versionOf(String root) {
    final version = File(p.join(root, "bin", "cache", "flutter.version.json"));
    return version.existsSync()
        ? "${md5.convert(version.readAsBytesSync())}"
        : null;
  }

  /// Where each package is.
  final Map<String, String> roots;

  /// The folders whose packages never change in place: another version has
  /// another folder.
  final List<String> fixed;

  final String flutter;

  bool isFixed(String root) => fixed.any((folder) => p.isWithin(folder, root));
}
