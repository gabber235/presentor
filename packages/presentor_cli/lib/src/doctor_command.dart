import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/folder_checks.dart";
import "package:presentor_cli/src/doctor/sound_checks.dart";
import "package:presentor_cli/src/linux_libraries.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_timing/host.dart";

/// How to call `presentor doctor`.
const doctorUsage = """
presentor doctor

Checks this talks folder: the Flutter version, the workspace, the launcher,
the talks, the generated files, the files Presentor manages, the agent
skills and the git setup of studio files. Then it builds the talks and plays
them without a window to check their sounds, which takes minutes the first
time. Prints a fix for each problem and exits non zero when there is one.
""";

/// `presentor doctor`: checks the talks folder and prints how to fix what is
/// wrong; exits non zero when something is.
Future<void> runDoctor(List<String> arguments) async {
  if (arguments.helpOr(doctorUsage)) return;
  final root = TalksFolder.rootOf();
  final quick = doctorFolder(
    root,
    flutterVersion: await flutterVersionOnPath(),
    linuxLibraries: await missingLinuxLibraries(),
  );
  for (final finding in quick) {
    stdout.writeln(finding.report);
  }
  final broken = quick.any((it) => it.level == DoctorLevel.problem);
  if (!broken) {
    stdout.writeln(
      "        Building and playing the talks to check their sounds; the "
      "first time takes minutes",
    );
    await stdout.flush();
  }
  final played = soundFindings(
    broken ? const KindsWaiting() : await _playedKinds(),
  );
  for (final finding in played) {
    stdout.writeln(finding.report);
  }
  final problems = [
    ...quick,
    ...played,
  ].where((it) => it.level == DoctorLevel.problem).length;
  stdout.writeln(
    problems == 0
        ? "\nNo problems in $root."
        : "\n$problems ${problems == 1 ? "problem" : "problems"} in $root.",
  );
  if (problems > 0) throw const CommandException.reported(1);
}

/// The version of the Flutter on the path, or `null` without one.
Future<String?> flutterVersionOnPath() async {
  try {
    final result = await HostProgram.flutter().run(["--version", "--machine"]);
    if (result.exitCode != 0) return null;
    final out = result.stdout as String;
    final json = jsonDecode(out.substring(out.indexOf("{")));
    return json is Map ? json["frameworkVersion"] as String? : null;
  } on Object {
    return null;
  }
}

/// The sound kinds a play of each talk hits, from one headless run of the
/// timeline of every talk (`presentor deck timeline` without a talk), or
/// [KindsUnplayed] when the run fails.
Future<KindsPlay> _playedKinds() async {
  try {
    final report = await deckRun(DeckRequest.parse(["timeline"]));
    return KindsPlayed.ofTimelines(report.json);
  } on DeckFailure catch (error) {
    return KindsUnplayed(error.reason);
  } on CommandException catch (error) {
    return KindsUnplayed(error.message);
  }
}
