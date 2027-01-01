import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/runner_files.dart";
import "package:presentor_cli/src/create/runner_icons.dart";
import "package:presentor_cli/src/create/space_runner_files.dart";
import "package:presentor_cli/src/doctor/space_checks.dart";
import "package:presentor_cli/src/setup/agents.dart";
import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/marker_block.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_timing/host.dart";

/// The file every agent reads for how to work in the folder.
const agentsFile = "AGENTS.md";

/// The line an agent's own instructions file gets to pull in [agentsFile].
const pointerLine = "@AGENTS.md";

/// What the managed block of [agentsFile] says: how to work in a Presentor
/// talks folder.
const agentsBlock = """
## Presentor talks folder

This folder holds talks made with Presentor: every slide is Flutter code.
This part between the presentor markers is written by `presentor setup sync`
and replaced on every upgrade; put your own notes outside it.

- **Start of a session**: run `presentor upgrade --check`. When it reports a
  newer version, tell the presenter and upgrade with the `upgrade` skill
  once they agree.
- **Something is off** (a build fails, a talk is missing, files look
  stale): run `presentor doctor` and apply the fixes it prints.
- **Talks** live in `talks/<name>/`, one package each, whose pubspec names
  its deck under `presentor: deck:`. The app in `launcher/` runs them all.
  The folder's look is `presentor: style:` in the root `pubspec.yaml`.
- **Skills**: use the `talk` skill to plan a new talk or rework a story,
  the `presentor` skill before writing or checking slide code, the `style`
  skill to change a look or check the house style, and the `upgrade` skill
  to update Presentor. They are in this folder for each agent (such as
  `.claude/skills/` and `.agents/skills/`).
- **Files Presentor manages** (the launcher's runner files and the skills)
  are listed in `.presentor/managed.json`. Change them only when needed:
  `presentor upgrade` replaces untouched ones and leaves a changed one
  alone with the new template next to it as `<file>.presentor-new` to
  merge (an image is kept or replaced, not merged); delete that file once
  done.

| To | Run |
| --- | --- |
| List the talks | `presentor talks` |
| Present a talk | `presentor run <talk>` |
| Render or check slides headless | `presentor deck help` |
| Show or set a talk's studio timings and its voice and sound clips | `presentor studio help` |
| Rewrite the launcher's talk list and each talk's style | `presentor generate` |
| Build an app for one talk | `presentor build <talk> [platform]` |
| Check the folder | `presentor doctor` |
| Update Presentor | `presentor upgrade` (`--check` only looks) |
| Write the skills for another agent | `presentor setup sync --agent <name>` |
""";

/// The bytes of the runner files Presentor manages, by their path below the
/// root: the native files of [runnerFiles], or [spaceRunnerFiles] for talks
/// [withSpace], and the icons of [runnerIcons].
Map<String, List<int>> managedRunnerFiles({required bool withSpace}) => {
  for (final MapEntry(:key, :value)
      in (withSpace ? spaceRunnerFiles : runnerFiles).entries)
    "${FolderTemplate.launcherFolder}/$key": utf8.encode(value),
  for (final MapEntry(:key, :value) in bundledRunnerIcons.entries)
    "${FolderTemplate.launcherFolder}/$key": base64.decode(value),
};

/// The hashes of Flutter's stock icons and runner files, which count as
/// untouched, by their path below the root.
Map<String, Set<String>> get _stockRunnerIcons => {
  for (final MapEntry(:key, :value) in {
    ...runnerIcons,
    ...stockRunnerFiles,
  }.entries)
    "${FolderTemplate.launcherFolder}/$key": {value},
};

/// Whether [path] belongs to the managed runner files.
bool ownsRunnerFile(String path) =>
    path.startsWith("${FolderTemplate.launcherFolder}/");

/// Whether [path] belongs to the skills of any agent.
bool ownsSkillFile(String path) =>
    agents.values.any((agent) => agent.owns(path));

/// The skill files of every agent in [names], by their path below the root.
Map<String, String> skillFilesFor(Iterable<String> names) => {
  for (final name in names) ...agents[name]!.filesFor(bundledSkills),
};

/// The decisions for the managed runner files of the folder at [root], whose
/// talks draw [withSpace] or not. A folder whose last talk with 3D is gone gets
/// the runner of a plain one back where nobody changed it, and keeps
/// [amdHeader] for as long as something in its Linux runner names it.
List<ManagedChange> planRunnerFiles(
  String root,
  ManagedState state, {
  required bool withSpace,
}) {
  const launcher = FolderTemplate.launcherFolder;
  const linux = "$launcher/$linuxRunner";
  List<ManagedChange> plan({required bool withHeader}) => planManaged(
    root,
    {
      if (state.files.containsKey(linux)) linux: utf8.encode(plainLinuxRunner),
      ...managedRunnerFiles(withSpace: withSpace),
      if (withHeader)
        "$launcher/$amdHeader": utf8.encode(spaceRunnerFiles[amdHeader]!),
    },
    state,
    owns: ownsRunnerFile,
    stock: _stockRunnerIcons,
  );
  final changes = plan(withHeader: withSpace);
  if (withSpace || !state.files.containsKey("$launcher/$amdHeader")) {
    return changes;
  }
  final isReplaced = changes.any(
    (change) => change.path == linux && change.outcome.writes,
  );
  final isNeeded = needsAmdHeader(
    p.join(root, launcher),
    withoutRunner: isReplaced,
  );
  return isNeeded ? plan(withHeader: true) : changes;
}

/// The decisions for the skill files of the folder at [root], for the
/// agents of [state].
List<ManagedChange> planSkillFiles(String root, ManagedState state) =>
    planManaged(
      root,
      skillFilesFor(
        state.agents,
      ).map((path, text) => MapEntry(path, utf8.encode(text))),
      state,
      owns: ownsSkillFile,
    );

/// Checks every place that [syncRunnerFiles] and [syncSetup] write to or
/// delete from in the folder at [root], for a command that does more before
/// them.
///
/// Throws a [CommandException] when the state cannot be read or a place is
/// not in the folder.
void checkManaged(TalksFolder folder) {
  final root = folder.root;
  final state = ManagedState.read(root);
  state.agents.addAll(pickAgents(root, known: state.agents));
  planRunnerFiles(root, state, withSpace: folder.hasTalksWithSpace);
  planSkillFiles(root, state);
}

/// What [syncSetup] did.
class SetupReport {
  /// A report of the [agents] written for, the [changes] to skill files,
  /// the instructions files that were written or got a pointer, and the
  /// [git] setup of studio files that was written.
  const SetupReport(
    this.agents,
    this.changes,
    this.instructions,
    this.git,
    this.byHand,
  );

  /// The agents the folder now has skills for.
  final Set<String> agents;

  /// What happened to each skill file.
  final List<ManagedChange> changes;

  /// The instructions files that were written or changed.
  final List<String> instructions;

  /// What was written of the git setup of studio files and audio
  /// ([syncStudioGit], [syncAudioLfs]).
  final List<GitRequirement> git;

  /// What of the git setup the presenter does by hand, such as a line in a
  /// push hook of the folder's own ([GitRequirement.byHandIn]).
  final List<String> byHand;
}

/// Writes the skills for [agents] (see [pickAgents] for how they are
/// chosen), the managed block of [agentsFile] and a pointer to it in each
/// agent's own instructions file, into the folder at [root]. Records the
/// skills in [ManagedState] so later syncs replace only untouched ones.
/// Sets up git to merge, add and diff studio files ([syncStudioGit]).
///
/// Throws a [FormatException] when an agent name is unknown or the block of
/// [agentsFile] is broken.
SetupReport syncSetup(String root, {Iterable<String> agents = const []}) {
  final state = ManagedState.read(root);
  state.agents.addAll(pickAgents(root, requested: agents, known: state.agents));
  final changes = planSkillFiles(root, state);
  applyManaged(root, changes, state);

  final instructions = <String>[];
  final agentsPath = File(p.join(root, agentsFile));
  final before = agentsPath.existsSync() ? agentsPath.readAsStringSync() : null;
  final after = upsertMarkedBlock(before, agentsBlock);
  if (after != before) {
    agentsPath.replaceWithString(after);
    instructions.add(agentsFile);
  }
  for (final name in state.agents) {
    final pointer = _addPointer(root, name);
    if (pointer != null) instructions.add(pointer);
  }

  state
    ..version = cliVersion
    ..write(root);
  return SetupReport(
    state.agents,
    changes,
    instructions,
    [...syncStudioGit(root), ...syncAudioLfs(root)],
    [
      for (final requirement in [
        ...missingStudioGit(root),
        ...missingAudioLfs(root),
      ])
        ?requirement.byHandIn(root),
    ],
  );
}

/// Adds [pointerLine] to the instructions file of agent [name] when it does
/// not mention [agentsFile] yet; returns the file when it changed.
String? _addPointer(String root, String name) {
  final pointer = agents[name]!.pointerFile;
  if (pointer == null) return null;
  final file = File(p.join(root, pointer));
  if (!file.existsSync()) {
    file.writeAsStringSync(
      "$pointerLine\n\nThe instructions for this folder are in $agentsFile.\n",
    );
    return pointer;
  }
  final text = file.readAsStringSync();
  if (text.contains(agentsFile)) return null;
  file.replaceWithString("${text.trimRight()}\n\n$pointerLine\n");
  return pointer;
}

/// Brings the managed runner files of [folder] to the current templates for
/// its talks and records them; returns what happened to each.
List<ManagedChange> syncRunnerFiles(TalksFolder folder) {
  final root = folder.root;
  final state = ManagedState.read(root);
  final changes = planRunnerFiles(
    root,
    state,
    withSpace: folder.hasTalksWithSpace,
  );
  applyManaged(root, changes, state);
  state.write(root);
  return changes;
}

/// How to call `presentor setup`.
const setupUsage = """
presentor setup sync [--agent <name>]...

Writes Presentor's skills into this talks folder for each coding agent it
finds (or those named), the Presentor part of AGENTS.md between the
presentor markers, a line pointing to AGENTS.md in CLAUDE.md or
GEMINI.md, and the git setup of studio files: the studio.db lines of
.gitattributes and .gitignore, and the local git config of the merge
driver, the clean filter and the diff (each clone needs it once). Your own text outside the markers stays as it is; a skill file
you changed is kept, with the new one next to it as <file>.presentor-new.

Options
  --agent <name>   claude, codex, gemini, cursor or all; may repeat or be a
                   comma list. Without it: the agents the folder already
                   has, or every agent when none is found.
""";

/// Reads `--agent` options from [arguments]; throws a [FormatException] for
/// anything else.
List<String> parseAgentOptions(List<String> arguments) {
  final requested = <String>[];
  for (var i = 0; i < arguments.length; i++) {
    final argument = arguments[i];
    if (argument.startsWith("--agent=")) {
      requested.add(argument.substring("--agent=".length));
    } else if (argument == "--agent" && i + 1 < arguments.length) {
      requested.add(arguments[++i]);
    } else {
      throw FormatException('Unknown argument "$argument".');
    }
  }
  return requested;
}

/// Prints [report] for the folder at [root].
void printSetupReport(SetupReport report) {
  stdout.writeln("Skills for ${(report.agents.toList()..sort()).join(", ")}");
  describeManaged(report.changes).forEach(stdout.writeln);
  for (final file in report.instructions) {
    stdout.writeln("  $file: written");
  }
  for (final requirement in report.git) {
    stdout.writeln("  ${requirement.line}: written");
  }
  for (final step in report.byHand) {
    stdout.writeln("  To do by hand: $step");
  }
}
