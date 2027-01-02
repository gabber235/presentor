import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/dart_directives.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/talks_folder.dart";

/// The package that draws 3D on a slide.
const spacePackage = "presentor_3d";

/// What `flutter test` needs to draw 3D. It also draws everything flat a
/// little differently, so only what holds 3D gets them.
const spaceTestFlags = ["--enable-impeller", "--enable-flutter-gpu"];

/// Which talks hold 3D.
extension TalksWithSpace on TalksFolder {
  /// Whether a talk of this folder can show 3D ([hasSpace]).
  bool get hasTalksWithSpace => talks.any(hasSpace);

  /// Whether [talk] can show 3D: it depends on [spacePackage], itself or
  /// through a kit.
  bool hasSpace(Talk talk) =>
      needed(talk.package.dependencies).contains(spacePackage);

  /// Whether the Dart file [sketch] can show 3D by the packages that it, and
  /// every file it takes in from beside it, imports. It can when that cannot be
  /// read: 3D does not draw at all without [spaceTestFlags].
  bool sketchHasSpace(File sketch) => switch (sketchSources(sketch)) {
    (:final packages, files: _) => needed(packages).contains(spacePackage),
    null => true,
  };
}

/// The Dart file [sketch] with every file it takes in from beside it, and the
/// packages that these import. Null when that cannot be read.
({Set<String> packages, List<File> files})? sketchSources(File sketch) {
  final packages = <String>{};
  final files = <String, File>{};
  final open = [sketch.absolute.uri];
  while (open.isNotEmpty) {
    final uri = open.removeLast().normalizePath();
    final file = File.fromUri(uri);
    if (files.containsKey(file.path) || !file.existsSync()) continue;
    files[file.path] = file;
    final uris = directiveUris(file.readAsStringSync());
    if (uris == null) return null;
    for (final text in uris) {
      final target = Uri.tryParse(text);
      switch (target) {
        case Uri(scheme: "package", pathSegments: [final name, ...]):
          packages.add(name);
        case Uri(scheme: "" || "file", hasEmptyPath: false):
          open.add(uri.resolveUri(target));
        case _:
      }
    }
  }
  return (packages: packages, files: [...files.values]);
}

/// The text of each runner file of the launcher at [path] that 3D changes, by
/// its path in it ([plainRunners]).
Map<String, String> runnersOf(String path) => {
  for (final runner in plainRunners.keys)
    if (File(p.join(path, runner)) case final file when file.existsSync())
      runner: latin1.decode(file.readAsBytesSync()),
};

/// Whether a file of the Linux runner of the launcher at [path] names
/// [amdHeader] and so may not build without it. A runner that is put aside
/// ([withoutRunner]) does not count, nor does a template that waits to be
/// merged.
bool needsAmdHeader(String path, {required bool withoutRunner}) {
  final linux = Directory(p.join(path, "linux"));
  if (!linux.existsSync()) return false;
  final aside = {
    p.join(path, amdHeader),
    if (withoutRunner) p.join(path, linuxRunner),
  };
  return linux
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where(
        (file) =>
            !aside.any((other) => p.equals(other, file.path)) &&
            !file.path.endsWith(proposalSuffix) &&
            !p.split(file.path).contains("ephemeral"),
      )
      .any((file) => latin1.decode(file.readAsBytesSync()).namesAmdHeader);
}

/// Whether the Linux runner of the launcher at [path] lost what keeps depth
/// from getting lost on an AMD card.
bool _losesDepth(String path) {
  final runner = File(p.join(path, linuxRunner));
  return runner.existsSync() &&
      !latin1.decode(runner.readAsBytesSync()).keepsDepth;
}

/// Whether the launcher of [folder] can draw the 3D its talks hold, or `null`
/// when no talk holds any.
DoctorFinding? spaceFinding(TalksFolder folder) {
  const check = "3D";
  if (!folder.hasTalksWithSpace) return null;
  const launcher = FolderTemplate.launcherFolder;
  final missing = [
    for (final MapEntry(key: runner, value: text) in runnersOf(
      p.join(folder.root, launcher),
    ).entries)
      if (!text.switchesOnGpu(runner)) "$launcher/$runner",
  ];
  if (missing.isEmpty && _losesDepth(p.join(folder.root, launcher))) {
    return const DoctorFinding(
      check,
      DoctorLevel.warning,
      "On Linux with an AMD graphics card, parts of the 3D scene may "
          "disappear.",
      "Run `presentor upgrade`. If it creates "
          "`$launcher/$linuxRunner$proposalSuffix`, copy these two lines into "
          "`my_application.cc`.\n"
          'Put `#include "amd_lost_depth.h"` with the other includes.\n'
          "Put `KeepDepthOnAmdCards();` first inside `my_application_new`.",
    );
  }
  if (missing.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "The launcher can draw talks with 3D.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "A talk needs 3D. Presentor couldn't find the Flutter GPU settings in "
    "${missing.join(" and ")}.",
    [
      "Run `presentor upgrade`.",
      "For each affected file, copy the Flutter GPU settings from its "
          "`$proposalSuffix` file if one was created.",
      if (missing.contains("$launcher/$linuxRunner"))
        'On Linux, also copy `#include "amd_lost_depth.h"` with the other '
            "includes and put `KeepDepthOnAmdCards();` first inside "
            "`my_application_new`.",
      "Then run `presentor doctor` again.",
    ].join(" "),
  );
}
