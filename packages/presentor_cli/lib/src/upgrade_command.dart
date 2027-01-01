import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/setup/bundle.g.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:presentor_cli/src/setup/runner_sync.dart";
import "package:presentor_cli/src/setup/setup_sync.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_cli/src/upgrade/versions.dart";
import "package:presentor_cli/src/version.dart";
import "package:presentor_timing/host.dart";
import "package:pub_semver/pub_semver.dart";

/// How to call `presentor upgrade`.
const upgradeUsage = """
presentor upgrade [--check | --notes <version>]

Brings this talks folder to the latest Presentor: sets the Presentor
packages to the latest version on pub.dev (a folder that uses a checkout or
a git repository keeps it), runs flutter pub get, refreshes the launcher's
runner files and the agent skills, runs presentor generate and
dart fix --apply, then prints the notes for your agent. When a step fails,
run it again: it goes on, and still prints the notes.

A runner or skill file you changed is kept; the new one is written next to
it as <file>.presentor-new to merge.

Options
  --check            only say whether there is anything to upgrade
  --notes <version>  only print the notes of every release after <version>,
                     such as the one the talks were made with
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
  /// A plan for a folder using [use], with [latest] on pub.dev. Its pubspecs
  /// ask a server for the framework packages [asked], of which pub fetched the
  /// versions [installed], by package.
  const UpgradePlan(
    this.use,
    this.latest, {
    this.asked = const [],
    this.installed = const {},
  });

  /// How the folder gets the framework, or `null` when no package uses it.
  final FrameworkUse? use;

  /// The latest version on pub.dev, or `null` when unknown.
  final String? latest;

  /// Each framework package a pubspec asks a server for, and what it asks.
  final List<(String, HostedUse)> asked;

  /// The version of each framework package that pub fetched last.
  final Map<String, String> installed;

  /// Whether a later version than this command line is published, so the
  /// command line must be updated first.
  bool get cliBehind => isNewer(latest, cliVersion);

  /// What the folder asks for that is older than [latest], or `null`. A
  /// constraint without a lowest version, such as `any`, keeps what pub
  /// fetched, so that version counts.
  (String, HostedUse)? get behind =>
      [
        if (use case final HostedUse hosted) ("presentor", hosted),
        ...asked,
      ].where((entry) {
        final (package, use) = entry;
        if (use.floor case final floor?) return isNewer(latest, floor);
        final fetched = installed[package];
        return latest != null && (fetched == null || isNewer(latest, fetched));
      }).firstOrNull;

  /// The version to set the hosted packages to, or `null` to keep them.
  String? get target =>
      use is HostedUse && !cliBehind && behind != null ? latest : null;
}

/// `presentor upgrade [--check | --notes <version>]`; see [upgradeUsage].
///
/// Throws a [CommandException] when a step fails. The notes are only counted
/// as given ([ManagedState.migrated]) once they were printed, so a next run
/// prints them however far this one got.
Future<void> runUpgrade(List<String> arguments) async {
  if (arguments case ["--notes", final version]) return _printNotes(version);
  if (arguments.helpOr(upgradeUsage, known: const {"--check"})) return;

  final root = TalksFolder.rootOf();
  final folder = TalksFolder.read(root);
  final pubspecs = {root, for (final package in folder.packages) package.path};
  final use = _useOf(folder, pubspecs);
  final check = arguments.isNotEmpty;
  final latest = use is HostedUse || check ? await latestFromPubDev() : null;
  final lock = File(p.join(root, "pubspec.lock"));
  Map<String, String> resolved() =>
      lock.existsSync() ? resolvedFramework(lock.readAsStringSync()) : const {};
  final plan = UpgradePlan(
    use,
    latest,
    asked: _askedOf(root, pubspecs),
    installed: resolved(),
  );
  checkManaged(folder);
  final state = ManagedState.read(root);
  if (check) return _printCheck(plan, state);
  if (plan.cliBehind) throw CommandException(_cliBehind(plan.latest!));

  if (plan.target case final target?) {
    for (final dir in pubspecs) {
      final file = File(p.join(dir, "pubspec.yaml"));
      final text = file.readAsStringSync();
      final bumped = bumpFramework(text, target);
      if (bumped != text) file.replaceWithString(bumped);
    }
    stdout.writeln("Presentor packages set to ^$target");
  } else if (use is HostedUse && latest == null) {
    stdout.writeln(
      "Could not reach pub.dev; keeping Presentor ${use.constraint}.",
    );
  }

  stdout.writeln("Getting packages");
  await HostProgram.flutter().output([
    "pub",
    if (use is GitUse) ...["upgrade", ...resolved().keys] else "get",
  ], root);
  final got = resolved();
  final other = {
    "presentor",
    for (final (package, _) in plan.asked) package,
  }.where((package) => (got[package] ?? cliVersion) != cliVersion).firstOrNull;
  if (use is HostedUse && other != null) {
    throw CommandException(
      "This folder got $other ${got[other]}, but this command is $cliVersion, "
      "so nothing else was changed. "
      "${latest == null ? "Run presentor upgrade again once pub.dev can be reached." : "Run flutter pub upgrade $other, then presentor upgrade again."}",
    );
  }

  final runner = syncRunnerFiles(TalksFolder.find(Directory(root)));
  final setup = syncSetup(root);
  stdout.writeln("Runner files");
  describeManaged(runner).forEach(stdout.writeln);
  printSetupReport(setup);
  await generate(TalksFolder.find(Directory(root)));
  stdout.writeln("Applying dart fix");
  await HostProgram.dart().output(["fix", "--apply"], root);

  _printLeft(
    merges: [
      for (final change in [...runner, ...setup.changes])
        if (change.outcome == ManagedOutcome.needsMerge) change.path,
    ],
    notes: notesBetween(state.migrated, cliVersion),
  );
  await stdout.flush();
  ManagedState.read(root)
    ..migrated = cliVersion
    ..write(root);
}

/// How [folder] gets the framework: what its root overrides, or else what its
/// packages in [pubspecs] ask for, the launcher first.
FrameworkUse? _useOf(TalksFolder folder, Iterable<String> pubspecs) => [
  for (final file in [
    p.join(folder.root, "pubspec_overrides.yaml"),
    for (final dir in [folder.root, ?folder.launcher?.path, ...pubspecs])
      p.join(dir, "pubspec.yaml"),
  ])
    if (File(file).existsSync()) ?frameworkUseOf(File(file).readAsStringSync()),
].firstOrNull;

/// The framework packages that the packages in [pubspecs] get from a server,
/// without those the folder at [root] gets from elsewhere.
List<(String, HostedUse)> _askedOf(String root, Iterable<String> pubspecs) {
  final elsewhere = {
    for (final name in ["pubspec_overrides.yaml", "pubspec.yaml"])
      if (File(p.join(root, name)) case final file when file.existsSync())
        ...overriddenFramework(file.readAsStringSync()),
  };
  return [
    for (final dir in pubspecs)
      for (final entry in hostedFrameworkOf(
        File(p.join(dir, "pubspec.yaml")).readAsStringSync(),
      ))
        if (!elsewhere.contains(entry.$1)) entry,
  ];
}

void _printLeft({
  required List<String> merges,
  required List<(String, String)> notes,
}) {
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
  notes.forEach(_printNote);
  stdout.writeln("\nThen run presentor doctor.");
}

void _printNote((String, String) note) {
  final (version, text) = note;
  stdout.writeln("\n## Presentor $version\n\n$text");
}

void _printNotes(String from) {
  try {
    Version.parse(from);
  } on FormatException {
    throw CommandException.usage(
      '"$from" is not a version, such as 0.1.3.\n\n$upgradeUsage',
    );
  }
  final notes = notesBetween(from, cliVersion);
  if (notes.isEmpty) {
    stdout.writeln("No release after $from up to $cliVersion has notes.");
    return;
  }
  notes.forEach(_printNote);
}

void _printCheck(UpgradePlan plan, ManagedState state) {
  if (plan.cliBehind) {
    stdout.writeln(_cliBehind(plan.latest!));
    return;
  }
  <String>[
    switch (plan.use) {
      _ when plan.target != null =>
        "Presentor ${plan.target} is out (this folder asks for "
            "${plan.behind!.$1} ${plan.behind!.$2.constraint}); run "
            "presentor upgrade.",
      HostedUse(:final constraint) when plan.latest == null =>
        "Could not reach pub.dev to check for a newer Presentor "
            "(this folder asks for $constraint).",
      HostedUse(:final constraint) => "Presentor is up to date ($constraint).",
      PathUse() =>
        "Presentor comes from a checkout on this computer; this command is "
            "$cliVersion.",
      GitUse() =>
        "Presentor comes from a git repository; presentor upgrade "
            "fetches its latest commit. This command is $cliVersion.",
      null => "No package of this folder uses Presentor.",
    },
    if (state.version != cliVersion)
      "This folder was last synced by presentor "
          "${state.version ?? "before 0.1.0"}; "
          "run presentor upgrade to bring its runner files, skills and "
          "AGENTS.md to $cliVersion.",
    ?notesWaiting(state),
  ].forEach(stdout.writeln);
}

/// The line that says the notes of an upgrade were not given yet, such as
/// after one that failed or a sync of the skills alone, or `null`.
String? notesWaiting(ManagedState state) {
  final notes = notesBetween(state.migrated, cliVersion);
  if (notes.isEmpty) return null;
  final versions = notes.map((note) => note.$1).join(", ");
  return "The talks were not moved to Presentor $versions yet; run presentor "
      "upgrade, which prints how.";
}

String _cliBehind(String latest) =>
    "Presentor $latest is out but this presentor command is $cliVersion. "
    "Update it first with $cliUpdateCommand, then run presentor upgrade.";
