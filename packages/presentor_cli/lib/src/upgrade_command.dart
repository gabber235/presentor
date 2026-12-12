import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/upgrade/versions.dart";
import "package:presentor_cli/src/version.dart";

/// How to call `presentor upgrade`.
const upgradeUsage = """
presentor upgrade [--check]

Brings this talks folder to the latest Presentor: sets the Presentor
packages to the latest version on pub.dev (a folder that uses a checkout or
a git repository keeps it), runs flutter pub get, refreshes the launcher's
runner files and the agent skills, runs presentor generate and
dart fix --apply, then prints the notes for your agent.

A runner or skill file you changed is kept; the new one is written next to
it as <file>.presentor-new to merge.

Options
  --check   only say whether there is anything to upgrade
""";

/// The notes for agents of every release after [from] up to and including
/// [to], oldest first, leaving out empty ones. Without [from] (a folder
/// Presentor never synced) every release up to [to] counts.
List<(String, String)> notesBetween(
  String? from,
  String to, [
  Map<String, String> notes = migrationNotes,
]) {
  final versions =
      notes.keys
          .where(
            (version) =>
                (from == null || isNewer(version, from)) &&
                !isNewer(version, to),
          )
          .toList()
        ..sort((a, b) => isNewer(a, b) ? 1 : (isNewer(b, a) ? -1 : 0));
  return [
    for (final version in versions)
      if (notes[version]!.trim().isNotEmpty) (version, notes[version]!.trim()),
  ];
}

/// What `presentor upgrade` would change in a folder: the framework version
/// to move to, and whether the command line itself is behind.
class UpgradePlan {
  /// A plan for a folder using [use], with [latest] on pub.dev.
  const UpgradePlan(this.use, this.latest);

  /// How the folder gets the framework, or `null` when no package uses it.
  final FrameworkUse? use;

  /// The latest version on pub.dev, or `null` when unknown.
  final String? latest;

  /// Whether a later version than this command line is published, so the
  /// command line must be updated first.
  bool get cliBehind => isNewer(latest, cliVersion);

  /// The version to set the hosted packages to, or `null` to keep them.
  String? get target => switch (use) {
    final HostedUse hosted when !cliBehind && isNewer(latest, hosted.floor) =>
      latest,
    _ => null,
  };
}

/// `presentor upgrade [--check]`; see [upgradeUsage].
Future<void> runUpgrade(List<String> arguments) async {
  if (arguments.isNotEmpty &&
      const {"help", "-h", "--help"}.contains(arguments.first)) {
    stdout.write(upgradeUsage);
    return;
  }
  final check = arguments.contains("--check");
  final unknown = arguments.where((argument) => argument != "--check");
  if (unknown.isNotEmpty) {
    stderr
      ..writeln('Unknown argument "${unknown.first}".')
      ..writeln()
      ..write(upgradeUsage);
    exitCode = 64;
    return;
  }

  final root = TalksFolder.rootOf();
  final folder = TalksFolder.read(root);
  final pubspecs = {root, for (final package in folder.packages) package.path};
  final use = [
    for (final dir in [?folder.launcher?.path, ...pubspecs])
      ?frameworkUseOf(File(p.join(dir, "pubspec.yaml")).readAsStringSync()),
  ].firstOrNull;
  final latest = use is HostedUse || check ? await latestFromPubDev() : null;
  final plan = UpgradePlan(use, latest);
  final state = ManagedState.read(root);

  if (check) {
    _printCheck(plan, state.version);
    return;
  }
  if (plan.cliBehind) {
    stderr.writeln(_cliBehind(plan.latest!));
    exitCode = 1;
    return;
  }

  if (plan.target case final target?) {
    for (final dir in pubspecs) {
      final file = File(p.join(dir, "pubspec.yaml"));
      final text = file.readAsStringSync();
      final bumped = bumpFramework(text, target);
      if (bumped != text) file.writeAsStringSync(bumped);
    }
    stdout.writeln("Presentor packages set to ^$target");
  } else if (use is HostedUse && latest == null) {
    stdout.writeln(
      "Could not reach pub.dev; keeping Presentor ${use.constraint}.",
    );
  }

  final packages = FrameworkSource.packages.keys.toList();
  stdout.writeln("Getting packages");
  if (!await runTool("flutter", [
    "pub",
    if (use is GitUse) ...["upgrade", ...packages] else "get",
  ], root)) {
    return;
  }

  final runner = syncRunnerFiles(root);
  final setup = syncSetup(root);
  stdout.writeln("Runner files");
  describeManaged(runner).forEach(stdout.writeln);
  printSetupReport(setup);

  final launcher = await generate(await TalksFolder.find(Directory(root)));
  if (launcher == null) return;
  stdout.writeln("Applying dart fix");
  if (!await runTool("dart", ["fix", "--apply"], root)) return;

  final merges = [
    for (final change in [...runner, ...setup.changes])
      if (change.outcome == ManagedOutcome.needsMerge) change.path,
  ];
  final notes = notesBetween(state.version, cliVersion);
  stdout.writeln("\nThis folder is on Presentor $cliVersion.");
  if (merges.isEmpty && notes.isEmpty) {
    stdout.writeln("Nothing left to do; run presentor doctor to check.");
    return;
  }
  stdout.writeln("\nNotes for your agent");
  if (merges.isNotEmpty) {
    stdout.writeln(
      "\nThese files were changed in this folder, so Presentor kept them. "
      "Merge the new template from <file>$proposalSuffix into each, keeping "
      "the folder's own changes, then delete the $proposalSuffix file:",
    );
    for (final path in merges) {
      stdout.writeln("  $path");
    }
  }
  for (final (version, text) in notes) {
    stdout.writeln("\n## Presentor $version\n\n$text");
  }
  stdout.writeln("\nThen run presentor doctor.");
}

void _printCheck(UpgradePlan plan, String? synced) {
  if (plan.cliBehind) {
    stdout.writeln(_cliBehind(plan.latest!));
    return;
  }
  <String>[
    switch (plan.use) {
      _ when plan.target != null =>
        "Presentor ${plan.target} is out (this folder asks for "
            "${(plan.use! as HostedUse).constraint}); run presentor upgrade.",
      HostedUse(:final constraint) when plan.latest == null =>
        "Could not reach pub.dev to check for a newer Presentor "
            "(this folder asks for $constraint).",
      HostedUse(:final constraint) => "Presentor is up to date ($constraint).",
      PathUse() => "Presentor comes from a checkout on this computer.",
      GitUse() =>
        "Presentor comes from a git repository; presentor upgrade "
            "fetches its latest commit.",
      null => "No package of this folder uses Presentor.",
    },
    if (synced != cliVersion)
      "This folder was last synced by presentor ${synced ?? "before 0.1.0"}; "
          "run presentor upgrade to bring its runner files, skills and "
          "AGENTS.md to $cliVersion.",
  ].forEach(stdout.writeln);
}

String _cliBehind(String latest) =>
    "Presentor $latest is out but this presentor command is $cliVersion. "
    "Update it first with $cliUpdateCommand, then run presentor upgrade.";
