// Prints the rehearsal report of a deck: for every step its planned time,
// the time usually spent on it in the latest rehearsals, and whether it
// needs trimming or has room to spare.
//
// Usage: presentor rehearsals [talk]
//
// Plain Dart without Flutter, so it runs anywhere. It reads the format that
// RehearsalFile in package:presentor writes, and takes the usual time the
// same way: the median of the latest five runs.
// ignore_for_file: avoid_print

import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/talks_folder.dart";

const _recentRuns = 5;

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
  final folder = await TalksFolder.find();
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
  final runs = <Map<String, Object?>>[];
  for (final (index, run) in recorded.indexed) {
    if (run case {
      "seconds": final Map<String, Object?> seconds,
    } when seconds.values.every((value) => value is num)) {
      runs.add(seconds);
      continue;
    }
    final started = run is Map ? run["started"] : null;
    stderr.writeln(
      "Left out run ${index + 1}${started == null ? "" : ", of $started,"} "
      "of ${file.path}: it has no seconds for each step.",
    );
  }
  final plan = (json! as Map)["plan"];
  final steps = plan is Map ? plan["steps"] : null;
  if (steps is! List || !steps.every(_readsAsStep)) {
    throw CommandException(
      "${file.path} holds no plan of the talk that reads. The next rehearsal "
      "of presentor run $talk writes it.",
    );
  }

  Duration seconds(Object? value) =>
      Duration(milliseconds: ((value! as num) * 1000).round());

  Duration? usually(String key) {
    final times = [
      for (final run in runs.reversed)
        if (run[key] case final Object time) seconds(time),
    ].take(_recentRuns).toList()..sort();
    if (times.isEmpty) return null;
    final middle = times.length ~/ 2;
    if (times.length.isOdd) return times[middle];
    return (times[middle - 1] + times[middle]) ~/ 2;
  }

  print("Rehearsals: ${runs.length}, usual time from the latest $_recentRuns");
  print("");
  print("| Slide | Step | Note | Planned | Usually | Off | Hint |");
  print("|---|---|---|---|---|---|---|");

  var plannedTotal = Duration.zero;
  var usualTotal = Duration.zero;
  for (final step in steps.cast<Map<String, Object?>>()) {
    final key = step["key"]! as String;
    final planned = switch (step["plannedSeconds"]) {
      final Object value => seconds(value),
      null => null,
    };
    final usual = usually(key);
    plannedTotal += planned ?? Duration.zero;
    usualTotal += usual ?? Duration.zero;
    final off = planned != null && usual != null ? usual - planned : null;
    print(
      "| ${(step["slide"]! as int) + 1} "
      "| ${(step["stage"]! as int) + 1} $key "
      "| ${_short(step["firstNote"] as String?)} "
      "| ${planned?.clock ?? ""} "
      "| ${usual?.clock ?? ""} "
      "| ${off == null ? "" : off.signedClock} "
      "| ${_hint(planned, usual)} |",
    );
  }

  final total = switch ((plan as Map)["totalSeconds"]) {
    final num value => seconds(value),
    _ => null,
  };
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
