import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/marker_block.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_cli/src/talk_style.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:pub_semver/pub_semver.dart";
import "package:yaml/yaml.dart";

part "video_doctor.dart";

/// How serious a finding of `presentor doctor` is.
enum DoctorLevel {
  /// All is well.
  ok,

  /// Works, but should be looked at.
  warning,

  /// Something is broken; `presentor doctor` exits non zero.
  problem,
}

/// One result of `presentor doctor`.
class DoctorFinding {
  /// A finding of [check] at [level] saying [message], with [fix] telling
  /// what to do about it.
  const DoctorFinding(this.check, this.level, this.message, [this.fix]);

  /// The check that found it, such as `Flutter`.
  final String check;

  /// How serious it is.
  final DoctorLevel level;

  /// What was found.
  final String message;

  /// What to do about it, or `null` when nothing is needed.
  final String? fix;

  @override
  String toString() => "$check: ${level.name}: $message";
}

/// Checks the talks folder at [root], with [flutterVersion] the version of
/// the Flutter on the path (`null` when there is none), and what is known
/// of the sound kinds a play of each talk hits ([kinds]), which waits
/// until the talks are played. Reads files only; changes nothing.
List<DoctorFinding> doctorFolder(
  String root, {
  required String? flutterVersion,
  KindsPlay kinds = const KindsWaiting(),
}) {
  final findings = <DoctorFinding>[_flutter(root, flutterVersion)];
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
      _linuxVideo(),
    talks,
    ...style,
    if (talks.level != DoctorLevel.problem &&
        style.every((finding) => finding.level != DoctorLevel.problem))
      ..._generated(folder),
    ..._managed(root),
    studioGitFinding(root),
    audioLfsFinding(root),
    studioConflictsFinding(folder),
    studioSoundsFinding(folder),
    soundKindsFinding(kinds),
    if (kinds case final KindsPlayed played) ...[
      kindImportanceFinding(played),
      repeatedEffectsFinding(played),
    ],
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
          "make sure flutter --version works in this terminal.",
    );
  }
  try {
    if (VersionConstraint.parse(wanted).allows(Version.parse(version))) {
      return DoctorFinding(check, DoctorLevel.ok, "Flutter $version ($wanted)");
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
    if (!_sameCode(
      File(p.join(launcher.path, talksFile)),
      talksSource(folder.talks),
    ))
      p.relative(p.join(launcher.path, talksFile), from: folder.root),
    for (final talk in folder.talks)
      if (folder.hasStyle(talk) &&
          !_sameCode(
            File(p.join(talk.package.path, TalkStyle.file)),
            folder.styleOf(talk).source,
          ))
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
  } on Object catch (error) {
    return [
      DoctorFinding(
        "Managed files",
        DoctorLevel.problem,
        "${ManagedState.file} cannot be read: $error",
        "Delete ${ManagedState.file} and run presentor upgrade to record "
            "the files again.",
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
      "Run presentor upgrade",
    ),
    _skills(root, state),
  ];
}

DoctorFinding _changes(String check, List<ManagedChange> changes, String fix) {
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

/// Whether [file] holds [source], ignoring white space, which `dart format`
/// changes.
bool _sameCode(File file, String source) {
  if (!file.existsSync()) return false;
  String squeeze(String text) => text.replaceAll(RegExp(r"[\s,]"), "");
  return squeeze(file.readAsStringSync()) == squeeze(source);
}

/// The version of the Flutter on the path, or `null` without one.
Future<String?> flutterVersionOnPath() async {
  try {
    final result = await Process.run("flutter", [
      "--version",
      "--machine",
    ], runInShell: Platform.isWindows);
    if (result.exitCode != 0) return null;
    final out = result.stdout as String;
    final json = jsonDecode(out.substring(out.indexOf("{")));
    return json is Map ? json["frameworkVersion"] as String? : null;
  } on Object {
    return null;
  }
}

/// `presentor doctor`: checks the talks folder and prints how to fix what is
/// wrong; exits non zero when something is.
Future<void> runDoctor(List<String> arguments) async {
  if (arguments.isNotEmpty) {
    stdout.write("""
presentor doctor

Checks this talks folder: the Flutter version, the workspace, the launcher,
the talks, the generated files, the files Presentor manages, the agent
skills and the git setup of studio files. Prints a fix for each problem
and exits non zero when there is one.
""");
    return;
  }
  final root = TalksFolder.rootOf();
  final flutterVersion = await flutterVersionOnPath();
  final before = doctorFolder(root, flutterVersion: flutterVersion);
  final findings = before.any((f) => f.level == DoctorLevel.problem)
      ? before
      : doctorFolder(
          root,
          flutterVersion: flutterVersion,
          kinds: await _playedKinds(),
        );
  for (final finding in findings) {
    final mark = switch (finding.level) {
      DoctorLevel.ok => "ok     ",
      DoctorLevel.warning => "warning",
      DoctorLevel.problem => "problem",
    };
    stdout.writeln("$mark ${finding.check}: ${finding.message}");
    if (finding.fix case final fix? when finding.level != DoctorLevel.ok) {
      stdout.writeln("        Fix: $fix");
    }
  }
  final problems = findings.where((f) => f.level == DoctorLevel.problem).length;
  stdout.writeln(
    problems == 0
        ? "\nNo problems in $root."
        : "\n$problems ${problems == 1 ? "problem" : "problems"} in $root.",
  );
  if (problems > 0) exitCode = 1;
}

/// Whether the talks folder at [root] has git merge, add and diff studio
/// files through `presentor studio` ([missingStudioGit]).
DoctorFinding studioGitFinding(String root) => _gitFinding(
  root,
  "Studio in git",
  missingStudioGit(root),
  "studio.db files merge, add and diff through presentor studio",
);

/// Whether the talks folder at [root] keeps the audio of its talks in Git
/// LFS ([missingAudioLfs]).
DoctorFinding audioLfsFinding(String root) => _gitFinding(
  root,
  "Audio in Git LFS",
  missingAudioLfs(root),
  "the audio of every talk is stored and pushed through Git LFS",
);

/// The finding [check] of the git requirements [missing] in the folder at
/// [root]: ok with [ok] when none are, else a problem whose fix is what
/// the presenter does by hand and `presentor setup sync` for the rest.
DoctorFinding _gitFinding(
  String root,
  String check,
  List<GitRequirement> missing,
  String ok,
) {
  if (missing.isEmpty) return DoctorFinding(check, DoctorLevel.ok, ok);
  final byHand = [
    for (final requirement in missing) ?requirement.byHandIn(root),
  ];
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "Missing: ${missing.join("; ")}.",
    [
      ...byHand,
      if (byHand.length < missing.length)
        "Run presentor setup sync: it writes the lines, the local git config "
            "and the hooks, which every clone needs once.",
    ].join(" "),
  );
}

/// A note of the sounds no clip plays in the studio files of [folder]'s
/// talks ([StudioStore.unplayed]), with the command that removes them. It
/// is never a problem: sounds only grow on a branch until a prune. A file
/// that cannot be read is left to [studioConflictsFinding].
DoctorFinding studioSoundsFinding(TalksFolder folder) {
  final unplayed = <String, int>{};
  for (final talk in folder.talks) {
    try {
      final count = talk.readStudio((store) => store.unplayed.length);
      if (count > 0) unplayed[talk.id] = count;
    } on StudioFileException {
      continue;
    }
  }
  return DoctorFinding(
    "Studio sounds",
    DoctorLevel.ok,
    unplayed.isEmpty
        ? "every sound in a studio file is played by a clip"
        : "no clip plays some sounds of "
              "${[for (final MapEntry(key: talk, value: count) in unplayed.entries) "$talk ($count)"].join(", ")}; "
              "they stay until "
              "${unplayed.keys.map((talk) => "presentor studio sound prune $talk").join("; ")} "
              "removes them",
  );
}

/// The sound kinds a play of each talk hits, from one headless run of the
/// timeline of every talk (`presentor deck timeline` without a talk), or
/// [KindsUnplayed] when the run fails.
Future<KindsPlay> _playedKinds() async {
  final out = await IOOverrides.runZoned(
    () => deckRun(DeckRequest.parse(["timeline"])),
    stderr: _Quiet.new,
  );
  if (out == null) {
    exitCode = 0;
    return const KindsUnplayed();
  }
  return KindsPlayed.ofTimelines(
    jsonDecode(File(p.join(out.path, "report.json")).readAsStringSync())
        as Map<String, Object?>,
  );
}

/// What doctor knows of the sound kinds the talks' plays hit
/// ([soundKindsFinding]).
sealed class KindsPlay {
  const KindsPlay();
}

/// The talks were not played: doctor plays them only once it finds no
/// other problem, since a play needs a folder that builds.
final class KindsWaiting extends KindsPlay {
  /// The talks not played yet.
  const KindsWaiting();
}

/// The play of the talks failed.
final class KindsUnplayed extends KindsPlay {
  /// The talks that could not be played.
  const KindsUnplayed();
}

/// The sound kinds each talk's play hits, a kit's among them, by talk id:
/// one for each cue that hits a kind, with the importance its beat gives;
/// and the kinds of each that the library has no sounds for.
final class KindsPlayed extends KindsPlay {
  /// The kinds of [talks], and of those the [silent] ones.
  const KindsPlayed(
    this.talks, {
    this.silent = const {},
    this.repeated = const {},
  });

  /// The kinds in [json], the report of a timeline of every talk
  /// (`presentor deck timeline` without a talk): each talk's timeline
  /// under `talks`, by id, with its kinds under `kinds`
  /// ([StudioTimeline.kinds]) and those the library has no sounds for
  /// under `silentKinds` ([StudioTimeline.silentKinds]).
  factory KindsPlayed.ofTimelines(Map<String, Object?> json) {
    final timelines = (json["talks"]! as Map).cast<String, Map>();
    return KindsPlayed(
      {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          talk: [
            for (final kind
                in (timeline["kinds"] as Map? ?? const {}).values.cast<Map>())
              SoundKind(
                kind["name"]! as String,
                importance: SoundImportance.values.byName(
                  kind["importance"]! as String,
                ),
              ),
          ],
      },
      repeated: {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          if (timeline["repeatedEffects"] case final Map effects
              when effects.isNotEmpty)
            talk: effects.cast<String, String>(),
      },
      silent: {
        for (final MapEntry(key: talk, value: timeline) in timelines.entries)
          talk: [...?(timeline["silentKinds"] as List?)?.cast<String>()],
      },
    );
  }

  /// The kinds each talk's play hits, by talk id.
  final Map<String, List<SoundKind>> talks;

  /// The kinds of each talk's play that the folder's library has no sounds
  /// for, by talk id, as its timeline found them.
  final Map<String, List<String>> silent;

  /// Effects worth varying, by talk and recording.
  final Map<String, Map<String, String>> repeated;
}

/// A suggestion when the same effect plays often or can repeat on live input.
DoctorFinding repeatedEffectsFinding(KindsPlayed played) {
  const check = "Repeated effects";
  if (played.repeated.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "no frequent identical effects found",
    );
  }
  final examples = [
    for (final talk in played.repeated.entries)
      for (final effect in talk.value.entries)
        "${talk.key}: ${effect.key} (${effect.value})",
  ];
  return DoctorFinding(
    check,
    DoctorLevel.warning,
    examples.join(", "),
    "Consider pitchSpread: 30 or alternatives on a script SoundTrack, or add recordings to the Studio sound group.",
  );
}

/// Whether every sound kind has one importance across the talks of the
/// folder ([played]): a kind is its name, with one group and one library
/// for the whole folder, so two importances of one name are a warning
/// that names each importance with its talks.
DoctorFinding kindImportanceFinding(KindsPlayed played) {
  const check = "Kind importance";
  final given = <String, Map<SoundImportance, Set<String>>>{};
  for (final MapEntry(key: talk, value: kinds) in played.talks.entries) {
    for (final kind in kinds) {
      ((given[kind.name] ??= {})[kind.importance] ??= {}).add(talk);
    }
  }
  final clashes = [
    for (final MapEntry(key: name, value: importances) in given.entries)
      if (importances.length > 1) name,
  ]..sort();
  if (clashes.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "every sound kind has one importance across the talks",
    );
  }
  String talksOf(Set<String> talks) => (talks.toList()..sort()).join(", ");
  return DoctorFinding(
    check,
    DoctorLevel.warning,
    "These sound kinds are given more than one importance: "
        "${[
          for (final name in clashes) "$name (${[for (final MapEntry(key: importance, value: talks) in given[name]!.entries) "${importance.name} in ${talksOf(talks)}"].join("; ")})",
        ].join(", ")}. "
        "A kind is its name, so each pick plays at the importance its own "
        "beat gives.",
    "Give each kind one importance, best as one constant that every talk "
        "and kit shares.",
  );
}

/// Whether every sound kind a play of a talk hits ([play], by talk id,
/// from one timeline of every talk, so a kind a kit declares counts too)
/// has sounds in the folder's library, as each timeline found
/// ([KindsPlayed.silent]): a kind with no group, or an empty one, plays
/// nothing. Talks not played yet, since other problems come first, or
/// that could not be played, such as on a library that cannot be read,
/// are a warning.
DoctorFinding soundKindsFinding(KindsPlay play) {
  const check = "Sound kinds";
  final Map<String, List<String>> silentKinds;
  switch (play) {
    case KindsWaiting():
      return const DoctorFinding(
        check,
        DoctorLevel.warning,
        "Not checked: the talks are played to find the sound kinds they hit "
            "only once no other problem is found, so this waits on the "
            "problems above.",
        "Fix the problems above, then run presentor doctor again.",
      );
    case KindsUnplayed():
      return const DoctorFinding(
        check,
        DoctorLevel.warning,
        "The talks could not be played to find the sound kinds they hit.",
        "Run presentor deck timeline to see why.",
      );
    case KindsPlayed(:final silent):
      silentKinds = silent;
  }
  final silent = <String, Set<String>>{};
  for (final MapEntry(key: talk, value: kinds) in silentKinds.entries) {
    for (final kind in kinds) {
      (silent[kind] ??= {}).add(talk);
    }
  }
  if (silent.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "every sound kind a talk's play hits has sounds in the library",
    );
  }
  final kinds = silent.keys.toList()..sort();
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "These sound kinds have no sounds in sounds/library.db, so they play "
        "nothing: ${[for (final kind in kinds) "$kind (${(silent[kind]!.toList()..sort()).join(", ")})"].join(", ")}.",
    "Give each sounds with presentor sounds add <kind> <file> source=.. "
        "license=.. author=.., or run presentor sounds starter.",
  );
}

/// A sink that drops what is written to it: the deck run's own messages,
/// which doctor sums up in its finding.
class _Quiet implements Stdout {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Whether any talk of [folder] has conflicts a git merge left in its
/// studio file ([StudioStore.conflicts]).
DoctorFinding studioConflictsFinding(TalksFolder folder) {
  const check = "Studio conflicts";
  final open = <String, int>{};
  final unreadable = <String>[];
  for (final talk in folder.talks) {
    try {
      final count = talk.studioConflicts;
      if (count > 0) open[talk.id] = count;
    } on StudioFileException catch (error) {
      unreadable.add("${talk.id}: ${error.message}");
    }
  }
  if (unreadable.isNotEmpty) {
    return DoctorFinding(
      check,
      DoctorLevel.problem,
      "These studio files cannot be read.",
      unreadable.join("\n"),
    );
  }
  if (open.isEmpty) {
    return const DoctorFinding(
      check,
      DoctorLevel.ok,
      "no studio file holds a conflict from a merge",
    );
  }
  return DoctorFinding(
    check,
    DoctorLevel.problem,
    "A merge left conflicts in the studio file of "
        "${[for (final MapEntry(key: talk, value: count) in open.entries) "$talk ($count)"].join(", ")}.",
    "Run ${open.keys.map((talk) => "presentor studio show $talk").join("; ")} "
        "and resolve each conflict with the command it gives.",
  );
}
