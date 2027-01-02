/// How serious a finding on a talks folder is.
enum DoctorLevel {
  /// All is well.
  ok,

  /// It could not be looked at.
  unchecked,

  /// Works, but should be looked at.
  warning,

  /// Something is broken, so `presentor check` fails.
  problem,
}

/// One result of a look at a talks folder.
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
