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

import "package:presentor_cli/src/talks_folder.dart";

const _recentRuns = 5;

/// A step needs trimming or has room once it is off its plan by this share
/// of the plan, and by at least [_minimumOff].
const _offShare = 0.2;
const _minimumOff = Duration(seconds: 10);

/// Lists the talks with rehearsals, or reports the rehearsals of one.
Future<void> runRehearsals(List<String> arguments) async {
  final folder = await TalksFolder.find();
  if (arguments.isEmpty) {
    print("Talks with rehearsals:");
    for (final talk in folder.talks) {
      if (File(talk.rehearsals).existsSync()) print("  ${talk.id}");
    }
    return;
  }
  final talk = folder.talk(arguments.first);
  if (arguments.length != 1 || talk == null) {
    stderr.writeln(
      "Usage: presentor rehearsals [talk]; talks: "
      "${folder.talks.map((talk) => talk.id).join(", ")}",
    );
    exitCode = 64;
    return;
  }
  reportRehearsals(File(talk.rehearsals));
}

/// Prints the report of the rehearsals recorded in [file].
void reportRehearsals(File file) {
  if (!file.existsSync()) {
    stderr.writeln("No rehearsals yet: ${file.path} does not exist.");
    exitCode = 1;
    return;
  }

  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final runs = [
    for (final run in json["runs"] as List? ?? const [])
      (run as Map<String, Object?>)["seconds"]! as Map<String, Object?>,
  ];
  final plan = json["plan"] as Map<String, Object?>?;
  if (plan == null) {
    stderr.writeln("The file has no plan of the deck yet.");
    exitCode = 1;
    return;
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
  for (final step in plan["steps"]! as List) {
    step as Map<String, Object?>;
    final key = step["key"]! as String;
    final planned = switch (step["plannedSeconds"]) {
      final Object value => seconds(value),
      null => null,
    };
    final usual = usually(key);
    plannedTotal += planned ?? Duration.zero;
    usualTotal += usual ?? Duration.zero;
    final off = planned != null && usual != null ? usual - planned : null;
    final name = key.substring(0, key.lastIndexOf("#"));
    print(
      "| ${(step["slide"]! as int) + 1} $name "
      "| ${(step["stage"]! as int) + 1} "
      "| ${_short(step["firstNote"] as String?)} "
      "| ${planned?.clock ?? ""} "
      "| ${usual?.clock ?? ""} "
      "| ${off == null ? "" : off.signedClock} "
      "| ${_hint(planned, usual)} |",
    );
  }

  final total = switch (plan["totalSeconds"]) {
    final Object value => seconds(value),
    null => null,
  };
  print("");
  print("Planned steps: ${plannedTotal.clock}");
  if (total != null) print("Planned for the deck: ${total.clock}");
  print("Usually, all steps: ${usualTotal.clock}");
  if (total != null) {
    print("Off the deck plan: ${(usualTotal - total).signedClock}");
  }
}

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
