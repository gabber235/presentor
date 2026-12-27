/// How serious a finding of `presentor doctor` is.
enum DoctorLevel {
  /// All is well.
  ok("ok     "),

  /// Works, but should be looked at.
  warning("warning"),

  /// Something is broken; `presentor doctor` exits non zero.
  problem("problem");

  const DoctorLevel(this.label);

  /// How it reads in a report, all as wide.
  final String label;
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

  /// The lines a person reads, with the [fix] unless all is well.
  String get report => [
    "${level.label} $check: $message",
    if (fix case final fix? when level != DoctorLevel.ok)
      "        Fix: ${fix.replaceAll("\n", "\n        ")}",
  ].join("\n");

  @override
  String toString() => "$check: ${level.name}: $message";
}
