import "package:presentor_cli/src/check/check_finding.dart";

/// What is off when the plays of several talks, by talk in [timelines], give one
/// sound kind more than one importance, or null when none does. A kind is its name, with one group and one library for
/// the whole folder.
CheckFinding? kindImportance(Map<String, Map<String, Object?>> timelines) {
  final given = <String, Map<String, Set<String>>>{};
  for (final MapEntry(key: talk, value: timeline) in timelines.entries) {
    for (final kind in (timeline["kinds"] as Map? ?? const {}).values) {
      final {"name": name as String, "importance": importance as String} =
          (kind as Map).cast<String, Object?>();
      ((given[name] ??= {})[importance] ??= {}).add(talk);
    }
  }
  final clashes = given.keys.where((name) => given[name]!.length > 1).toList()
    ..sort();
  if (clashes.isEmpty) return null;
  String importancesOf(String name) => [
    for (final MapEntry(key: importance, value: talks) in given[name]!.entries)
      "$importance in ${(talks.toList()..sort()).join(", ")}",
  ].join("; ");
  return CheckFinding(
    CheckLevel.look,
    place: "folder",
    message: [
      "sounds: these kinds have more than one importance, and each plays at "
          "the one its own beat gives:",
      for (final name in clashes) "  $name (${importancesOf(name)})",
    ].join("\n"),
    fix: "one constant per kind that every talk and kit shares",
  );
}
