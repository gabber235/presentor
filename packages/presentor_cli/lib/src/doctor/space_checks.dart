import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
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

  /// Whether the Dart file [source] can show 3D by the packages it imports.
  bool sketchHasSpace(String source) => needed([
    for (final found in _packageImport.allMatches(source)) found[1]!,
  ]).contains(spacePackage);
}

final _packageImport = RegExp(
  r"""^\s*(?:import|export)\s+["']package:([a-z0-9_]+)/""",
  multiLine: true,
);

/// The runner files that switch on Flutter GPU, which 3D draws with, by
/// their path in the launcher, and what they say then. The web needs nothing.
final _gpuSwitches = {
  "linux/runner/my_application.cc": RegExp(
    r"^\s*fl_dart_project_set_enable_flutter_gpu\(\s*\w+,\s*TRUE\)",
    multiLine: true,
  ),
  "macos/Runner/Info.plist": RegExp(
    r"<key>FLTEnableFlutterGPU</key>\s*<true\s*/>",
  ),
  "windows/runner/main.cpp": RegExp(
    r"^\s*\w+\.set_enable_flutter_gpu\(true\)",
    multiLine: true,
  ),
};

/// The runner files of the launcher at [path] that do not switch on Flutter
/// GPU, by their path in it.
List<String> runnersWithoutSpace(String path) => [
  for (final MapEntry(key: runner, value: isOn) in _gpuSwitches.entries)
    if (File(p.join(path, runner)) case final file when file.existsSync())
      if (!isOn.hasMatch(file.readAsStringSync())) runner,
];

/// Whether the Linux runner of the launcher at [path] lost what keeps depth
/// from getting lost on an AMD card.
bool _losesDepth(String path) {
  final runner = File(p.join(path, linuxRunner));
  return runner.existsSync() &&
      !_keepsDepth.hasMatch(runner.readAsStringSync());
}

final _keepsDepth = RegExp(r"^\s*KeepDepthOnAmdCards\(", multiLine: true);

/// Whether the launcher of [folder] can draw the 3D its talks hold, or `null`
/// when no talk holds any.
DoctorFinding? spaceFinding(TalksFolder folder) {
  const check = "3D";
  if (!folder.hasTalksWithSpace) return null;
  const launcher = FolderTemplate.launcherFolder;
  final missing = [
    for (final runner in runnersWithoutSpace(p.join(folder.root, launcher)))
      "$launcher/$runner",
  ];
  if (missing.isEmpty && _losesDepth(p.join(folder.root, launcher))) {
    return const DoctorFinding(
      check,
      DoctorLevel.warning,
      "The launcher can draw talks with 3D, but on Linux with an AMD card "
          "blocks of the picture can fall away.",
      "Run presentor upgrade. Where it leaves $launcher/$linuxRunner"
          ".presentor-new, copy the include of amd_lost_depth.h and the call of "
          "KeepDepthOnAmdCards from it, as the first line of "
          "my_application_new.",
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
    "A talk draws in 3D, but ${missing.join(" and ")} "
        "${missing.length == 1 ? "does" : "do"} not switch on Flutter GPU, so "
        "it cannot.",
    "Run presentor upgrade. Where it leaves a .presentor-new file, copy the "
        "Flutter GPU lines from it, and on Linux also the include of "
        "amd_lost_depth.h and the call of KeepDepthOnAmdCards.",
  );
}
