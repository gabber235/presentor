// Prints the rehearsal report of a deck: for every step its planned time,
// the time usually spent on it in the latest rehearsals, and whether it
// needs trimming or has room to spare.
//
// Usage: presentor rehearsals [talk]
//
// Plain Dart without Flutter, so it runs anywhere.
// ignore_for_file: avoid_print

import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_timing/presentor_timing.dart";

/// A step needs trimming or has room once it is off its plan by this share
/// of the plan, and by at least [_minimumOff].
const _offShare = 0.2;
const _minimumOff = Duration(seconds: 10);

/// How to call `presentor rehearsals`.
const rehearsalsUsage = """
presentor rehearsals [talk]

Lists the talks with recorded rehearsals, or compares the time spent on each
step of one talk with its plan, and says what to trim and where there is room.

To record one, run presentor run <talk>, pick Start rehearsal from the clock
in the presenter view and talk it through.
""";

/// Lists the talks with rehearsals, or reports the rehearsals of one.
Future<void> runRehearsals(List<String> arguments) async {
  if (arguments.askForHelp) {
    stdout.write(rehearsalsUsage);
    return;
  }
  if (arguments.length > 1) {
    throw CommandException.usage(
      "Name one talk, not ${arguments.length}.\n\n$rehearsalsUsage",
    );
  }
  final folder = TalksFolder.find();
  if (arguments.firstOrNull case final id?) {
    final talk = folder.known(id);
    reportRehearsals(File(talk.rehearsals), talk: id);
    return;
  }
  final rehearsed = [
    for (final talk in folder.talks)
      if (File(talk.rehearsals).existsSync()) talk.id,
  ];
  if (rehearsed.isEmpty) {
    print(_firstRehearsal(folder.talks.firstOrNull?.id ?? "<talk>"));
    return;
  }
  print("Talks with rehearsals:");
  for (final id in rehearsed) {
    print("  $id");
  }
}

String _firstRehearsal(String talk) =>
    "No rehearsals yet. To record the first:\n"
    "  1. presentor run $talk\n"
    "  2. Pick Start rehearsal from the clock in the presenter view, and talk "
    "it through.\n"
    "  3. presentor rehearsals $talk";

/// Prints the report of the rehearsals of [talk] recorded in [file].
///
/// A run that does not read is named on stderr and left out. Throws a
/// [CommandException] when nothing is recorded or the file does not read.
void reportRehearsals(File file, {required String talk}) {
  if (!file.existsSync()) throw CommandException(_firstRehearsal(talk));
  final Object? json;
  try {
    json = jsonDecode(file.readAsStringSync());
  } on FormatException catch (error) {
    throw CommandException(
      "${file.path} is no JSON: ${error.message}. $_restore",
    );
  }
  final recorded = json is Map ? json["runs"] ?? const <Object?>[] : null;
  if (recorded is! List) {
    throw CommandException("${file.path} holds no runs. $_restore");
  }
  final runs = <RehearsalRun>[];
  for (final (index, run) in recorded.indexed) {
    if (run case final Map<String, Object?> read when _readsAsRun(read)) {
      runs.add(RehearsalRun.fromJson(read));
      continue;
    }
    final started = run is Map ? run["started"] : null;
    stderr.writeln(
      "Left out run ${index + 1}${started == null ? "" : ", of $started,"} "
      "of ${file.path}: it has no start or no seconds for each step.",
    );
  }
  final written = (json! as Map)["plan"];
  final steps = written is Map ? written["steps"] : null;
  if (steps is! List || !steps.every(_readsAsStep)) {
    throw CommandException(
      "${file.path} holds no plan of the talk that reads. The next rehearsal "
      "of presentor run $talk writes it.",
    );
  }

  final plan = DeckPlan.fromJson({
    ...written as Map<String, Object?>,
    "totalSeconds": _plannedIn(written, "totalSeconds", "the deck", file),
    "steps": [
      for (final step in steps.cast<Map<String, Object?>>())
        {
          ...step,
          "plannedSeconds": _plannedIn(
            step,
            "plannedSeconds",
            "${step["key"]}",
            file,
          ),
        },
    ],
  });
  final history = RehearsalHistory(runs: runs, plan: plan);

  print(
    "Rehearsals: ${runs.length}, usual time from the latest "
    "${RehearsalHistory.recentRuns}",
  );
  print("");
  print("| Slide | Step | Note | Planned | Usually | Off | Hint |");
  print("|---|---|---|---|---|---|---|");

  var plannedTotal = Duration.zero;
  var usualTotal = Duration.zero;
  for (final PlannedStep(:key, :slide, :stage, :planned, :firstNote)
      in plan.steps) {
    final usual = history.usually(key);
    plannedTotal += planned ?? Duration.zero;
    usualTotal += usual ?? Duration.zero;
    final off = planned != null && usual != null ? usual - planned : null;
    print(
      "| ${slide + 1} "
      "| ${stage + 1} $key "
      "| ${_short(firstNote)} "
      "| ${planned?.clock ?? ""} "
      "| ${usual?.clock ?? ""} "
      "| ${off == null ? "" : off.signedClock} "
      "| ${_hint(planned, usual)} |",
    );
  }

  final total = plan.total;
  print("");
  print("Planned steps: ${plannedTotal.clock}");
  if (total != null) print("Planned for the deck: ${total.clock}");
  print("Usually, all steps: ${usualTotal.clock}");
  if (total != null) {
    print("Off the deck plan: ${(usualTotal - total).signedClock}");
  }
}

const _restore =
    "Bring back its last good version with git, or move it away to start "
    "over.";

bool _readsAsRun(Map<String, Object?> run) => switch (run) {
  {
    "started": final String started,
    "seconds": final Map<String, Object?> seconds,
  } =>
    DateTime.tryParse(started) != null && seconds.values.every(_readsAsSeconds),
  _ => false,
};

bool _readsAsSeconds(Object? value) =>
    value is num && (value * Duration.microsecondsPerSecond).isFinite;

/// The seconds [json] plans under [key], or `null` when it plans none or a time
/// that cannot be, which is named on stderr as that of [of].
Object? _plannedIn(
  Map<String, Object?> json,
  String key,
  String of,
  File file,
) {
  final planned = json[key];
  if (planned is! num || _readsAsSeconds(planned)) return planned;
  stderr.writeln(
    "Left out the time planned for $of in ${file.path}: $planned seconds "
    "cannot be.",
  );
  return null;
}

bool _readsAsStep(Object? step) => switch (step) {
  {"key": String _, "slide": int _, "stage": int _} =>
    step["plannedSeconds"] is num? && step["firstNote"] is String?,
  _ => false,
};

String _hint(Duration? planned, Duration? usual) {
  if (usual == null) return "not rehearsed";
  if (planned == null) return "no plan";
  final off = usual - planned;
  final threshold = planned * _offShare;
  if (off >= _minimumOff && off > threshold) return "trim";
  if (-off >= _minimumOff && -off > threshold) return "room";
  return "";
}

String _short(String? note) {
  if (note == null) return "";
  final clean = note.replaceAll("|", "/");
  return clean.length <= 48 ? clean : "${clean.substring(0, 47)}…";
}

extension on Duration {
  String get clock {
    final minutes = inMinutes;
    final rest = inSeconds.remainder(60).toString().padLeft(2, "0");
    return "$minutes:$rest";
  }

  String get signedClock => isNegative ? "-${abs().clock}" : "+$clock";
}
