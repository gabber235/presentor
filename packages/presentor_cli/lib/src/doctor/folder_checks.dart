import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/studio_checks.dart";
import "package:presentor_cli/src/doctor/video_checks.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/linux_libraries.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/marker_block.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/upgrade_command.dart";
import "package:presentor_cli/src/version.dart";
import "package:pub_semver/pub_semver.dart";
import "package:yaml/yaml.dart";

/// Checks the talks folder at [root], with [flutterVersion] the version of
/// the Flutter on the path (`null` when there is none), and
/// [linuxLibraries], how to install what Linux misses
/// ([missingLinuxLibraries]). Reads files only; changes nothing.
List<DoctorFinding> doctorFolder(
  String root, {
  required String? flutterVersion,
  String? linuxLibraries,
}) {
  final findings = <DoctorFinding>[
    _flutter(root, flutterVersion),
    if (linuxLibraries != null)
      DoctorFinding(
        "Linux libraries",
        DoctorLevel.problem,
        "libsecret is missing, so the launcher cannot be built.",
        linuxLibraries,
      ),
  ];
  final TalksFolder folder;
  try {
    folder = TalksFolder.read(root);
  } on Object catch (error) {
    return [
      ...findings,
      DoctorFinding(
        "Folder",
        DoctorLevel.problem,
        "The folder cannot be read: $error",
        "Fix the pubspec.yaml files it names, then run presentor doctor again.",
      ),
    ];
  }
  final talks = _talks(folder);
  final style = talks.level == DoctorLevel.problem
      ? const <DoctorFinding>[]
      : _style(folder);
  return [
    ...findings,
    _structure(root),
    _launcher(folder),
    if (Platform.isLinux &&
        folder.packages.any((p) => p.dependencies.contains("presentor_video")))
      linuxVideoFinding(),
    talks,
    ...style,
    if (talks.level != DoctorLevel.problem &&
        style.every((finding) => finding.level != DoctorLevel.problem))
      ..._generated(folder),
    ..._managed(root),
    ...gitFindings(root),
    studioConflictsFinding(folder),
    studioSoundsFinding(folder),
  ];
}

DoctorFinding _flutter(String root, String? version) {
  const check = "Flutter";
  final pubspec = loadYaml(
    File(p.join(root, "pubspec.yaml")).readAsStringSync(),
  );
  final environment = pubspec is YamlMap ? pubspec["environment"] : null;
  final wanted = environment is YamlMap && environment["flutter"] != null
      ? "${environment["flutter"]}"
      : FolderTemplate.flutterVersion;
  if (version == null) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "No flutter command on the path.",
      "Install Flutter (https://docs.flutter.dev/get-started/install) and "
          "make sure flutter --version works in this terminal; $setupGuide "
          "helps.",
    );
  }
  try {
    final found = Version.parse(version);
    if (VersionConstraint.parse(wanted).allows(found)) {
      final checked = VersionConstraint.parse(FolderTemplate.checkedFlutter);
      if (checked.allows(found)) {
        return DoctorFinding(
          check,
          DoctorLevel.ok,
          "Flutter $version ($wanted)",
        );
      }
      return DoctorFinding(
        check,
        DoctorLevel.warning,
        "Flutter $version is not one this Presentor was checked with "
            "(${FolderTemplate.checkedFlutter}), so the launcher may not build.",
        "Run presentor upgrade for a Presentor that knows it, or switch to a "
            "Flutter release that matches ${FolderTemplate.checkedFlutter}.",
      );
    }
  } on FormatException {
    return DoctorFinding(
      check,
      DoctorLevel.warning,
      "Cannot compare Flutter $version with $wanted.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "Flutter $version, but this folder needs $wanted.",
    "Run flutter upgrade, or switch to a Flutter release that matches $wanted.",
  );
}

DoctorFinding _structure(String root) {
  const check = "Folder";
  final yaml = loadYaml(File(p.join(root, "pubspec.yaml")).readAsStringSync());
  final listed = yaml is YamlMap && yaml["workspace"] is YamlList
      ? [for (final entry in yaml["workspace"] as YamlList) "$entry"]
      : null;
  if (listed == null) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "The root pubspec.yaml has no workspace list.",
      "Add workspace: with the launcher and each talk folder, as presentor "
          "create writes it.",
    );
  }
  final missing = [
    for (final entry in listed)
      if (!File(p.join(root, entry, "pubspec.yaml")).existsSync()) entry,
  ];
  if (missing.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "The workspace lists folders without a pubspec.yaml: "
          "${missing.join(", ")}.",
      "Remove them from workspace: in the root pubspec.yaml, or restore them.",
    );
  }
  final notJoined = [
    for (final entry in listed)
      if (loadYaml(File(p.join(root, entry, "pubspec.yaml")).readAsStringSync())
          case final YamlMap pubspec when pubspec["resolution"] != "workspace")
        entry,
  ];
  if (notJoined.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "These packages do not say resolution: workspace: "
          "${notJoined.join(", ")}.",
      "Add resolution: workspace to their pubspec.yaml.",
    );
  }
  if (!File(p.join(root, ".dart_tool", "package_config.json")).existsSync()) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "The packages were never fetched.",
      "Run flutter pub get at the root of the folder.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.ok,
    "A workspace of ${listed.length} packages",
  );
}

DoctorFinding _launcher(TalksFolder folder) {
  const check = "Launcher";
  final launcher = folder.launcher;
  if (launcher == null) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "No package says presentor: launcher: true.",
      "Add presentor: {launcher: true} to the launcher's pubspec.yaml.",
    );
  }
  if (!File(p.join(launcher.path, "lib", "main.dart")).existsSync()) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "The launcher ${launcher.name} has no lib/main.dart.",
      "Restore lib/main.dart: it calls runLauncher(talks) from "
          "talks.g.dart.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.ok,
    "The launcher is ${launcher.name}",
  );
}

DoctorFinding _talks(TalksFolder folder) {
  const check = "Talks";
  if (folder.talks.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "No talks found.",
      "A talk is a workspace package whose pubspec.yaml names its deck "
          "under presentor: deck:. Add its folder to workspace: in the root "
          "pubspec.yaml.",
    );
  }
  final missing = [
    for (final talk in folder.talks)
      if (!File(
        p.join(talk.package.path, "lib", "${talk.id}.dart"),
      ).existsSync())
        talk.id,
  ];
  if (missing.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "These talks have no lib/<name>.dart: ${missing.join(", ")}.",
      "Each talk exports its deck from lib/<package name>.dart.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.ok,
    "${folder.talks.length} talks: "
    "${folder.talks.map((talk) => talk.id).join(", ")}",
  );
}

List<DoctorFinding> _generated(TalksFolder folder) {
  const check = "Generated files";
  final launcher = folder.launcher;
  if (launcher == null) return const [];
  final stale = <String>[
    if (!File(
      p.join(launcher.path, talksFile),
    ).holdsCode(talksSource(folder.talks)))
      p.relative(p.join(launcher.path, talksFile), from: folder.root),
    for (final talk in folder.talks)
      if (folder.hasStyle(talk) &&
          !File(
            p.join(talk.package.path, TalkStyle.file),
          ).holdsCode(folder.styleOf(talk).source))
        p.relative(
          p.join(talk.package.path, TalkStyle.file),
          from: folder.root,
        ),
  ];
  final unlisted = [
    for (final talk in folder.talks)
      if (!launcher.dependencies.contains(talk.id)) talk.id,
  ];
  if (stale.isEmpty && unlisted.isEmpty) {
    return const [DoctorFinding(check, DoctorLevel.ok, "Up to date")];
  }
  return [
    DoctorFinding(
      check,
      DoctorLevel.problem,
      [
        if (stale.isNotEmpty) "Out of date: ${stale.join(", ")}.",
        if (unlisted.isNotEmpty)
          "The launcher does not depend on: ${unlisted.join(", ")}.",
      ].join(" "),
      "Run presentor generate.",
    ),
  ];
}

List<DoctorFinding> _style(TalksFolder folder) {
  const check = "Style";
  final List<String> warnings;
  try {
    warnings = styleWarnings(folder);
  } on TalksFolderException catch (error) {
    return [
      DoctorFinding(
        check,
        DoctorLevel.problem,
        error.message,
        "Fix presentor: style: in the pubspec it names.",
      ),
    ];
  }
  return [
    for (final warning in warnings)
      DoctorFinding(
        check,
        DoctorLevel.warning,
        warning,
        "Pick a darker or lighter colour under presentor: style: colors: in "
        "the pubspec, then run presentor generate.",
      ),
  ];
}

List<DoctorFinding> _managed(String root) {
  final ManagedState state;
  try {
    state = ManagedState.read(root);
  } on CommandException catch (error) {
    final [found, ...fix] = error.message.split("\n");
    return [
      DoctorFinding(
        "Managed files",
        DoctorLevel.problem,
        found,
        fix.join("\n"),
      ),
    ];
  }
  if (!ManagedState.existsIn(root)) {
    return const [
      DoctorFinding(
        "Managed files",
        DoctorLevel.problem,
        "Presentor has no record of the files it manages.",
        "Run presentor upgrade: it records the runner files, writes the "
            "agent skills and AGENTS.md.",
      ),
    ];
  }
  return [
    _changes(
      "Runner files",
      planRunnerFiles(root, state),
      state,
      "Run presentor upgrade",
    ),
    _skills(root, state),
    if (notesWaiting(state) case final waiting?)
      DoctorFinding(
        "Upgrade notes",
        DoctorLevel.problem,
        waiting,
        "Run presentor upgrade, follow its notes, then run presentor doctor "
            "again.",
      ),
  ];
}

DoctorFinding _changes(
  String check,
  List<ManagedChange> changes,
  ManagedState state,
  String fix,
) {
  final merges = [
    for (final change in changes)
      if (change.outcome == ManagedOutcome.needsMerge) change.path,
  ];
  final stale = [
    for (final change in changes)
      if (change.outcome.writes) change.path,
  ];
  final kept = changes
      .where((change) => change.outcome == ManagedOutcome.customised)
      .length;
  if (merges.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "Changed here while Presentor has a newer template: "
          "${merges.join(", ")}.",
      "$fix if it has not run yet, then merge each <file>$proposalSuffix "
          "into its file and delete the $proposalSuffix file.",
    );
  }
  if (stale.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "Missing or out of date: ${stale.join(", ")}.",
      "$fix.",
    );
  }
  final unrecorded = [
    for (final change in changes)
      if (change.outcome == ManagedOutcome.current &&
          state.files[change.path] != change.decision.record)
        change.path,
  ];
  if (unrecorded.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.warning,
      "Up to date, but ${ManagedState.file} still records an older version "
          "of: ${unrecorded.join(", ")}.",
      "$fix, which records them, so a next version replaces them.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.ok,
    "Up to date${kept == 0 ? "" : ", $kept changed here and kept"}",
  );
}

DoctorFinding _skills(String root, ManagedState state) {
  const check = "Skills";
  if (state.version != cliVersion) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "Synced by presentor ${state.version ?? "(unknown)"}, but this "
          "presentor is $cliVersion.",
      "Run presentor upgrade.",
    );
  }
  final changes = _changes(
    check,
    planSkillFiles(root, state),
    state,
    "Run presentor setup sync",
  );
  if (changes.level != DoctorLevel.ok) return changes;
  final agentsPath = File(p.join(root, agentsFile));
  String? block;
  try {
    block = agentsPath.existsSync()
        ? readMarkedBlock(agentsPath.readAsStringSync())
        : null;
  } on FormatException catch (error) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "$agentsFile: ${error.message}",
      "Fix the markers in $agentsFile, then run presentor setup sync.",
    );
  }
  if (block != agentsBlock.trim()) {
    return const DoctorFinding(
      check,
      DoctorLevel.problem,
      "The Presentor part of $agentsFile is missing or out of date.",
      "Run presentor setup sync.",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.ok,
    "${changes.message} for ${(state.agents.toList()..sort()).join(", ")}",
  );
}
