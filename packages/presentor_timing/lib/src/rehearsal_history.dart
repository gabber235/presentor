import "package:meta/meta.dart";
import "package:presentor_timing/src/durations.dart";

/// Every rehearsal of a deck, and the deck's plan as of the last one.
class RehearsalHistory {
  /// Creates a history of [runs] and the deck's [plan].
  RehearsalHistory({List<RehearsalRun>? runs, this.plan}) : runs = runs ?? [];

  /// Reads a history from the JSON [toJson] writes.
  factory RehearsalHistory.fromJson(Map<String, Object?> json) =>
      RehearsalHistory(
        runs: [
          for (final run in json["runs"] as List? ?? const [])
            RehearsalRun.fromJson(run as Map<String, Object?>),
        ],
        plan: switch (json["plan"]) {
          final Map<String, Object?> plan => DeckPlan.fromJson(plan),
          _ => null,
        },
      );

  /// The name of the file in a talk's folder that holds its rehearsals.
  static const file = "rehearsals.json";

  /// Every run, oldest first.
  final List<RehearsalRun> runs;

  /// The deck's plan as of the last run.
  DeckPlan? plan;

  /// How many of the latest runs [usually] looks at.
  static const recentRuns = 5;

  /// The time usually spent on the step with [key]: the median of the latest
  /// [recentRuns] runs that spent time on it, or `null` when none did.
  Duration? usually(String key) {
    final times = [
      for (final run in runs.reversed) ?run.steps[key],
    ].take(recentRuns).toList()..sort();
    if (times.isEmpty) return null;
    final middle = times.length ~/ 2;
    if (times.length.isOdd) return times[middle];
    return (times[middle - 1] + times[middle]) ~/ 2;
  }

  /// The history as JSON, as the rehearsals file stores it.
  Map<String, Object?> toJson() => {
    if (plan case final plan?) "plan": plan.toJson(),
    "runs": [for (final run in runs) run.toJson()],
  };
}

/// One run through a deck: the time spent on each step, by step key.
class RehearsalRun {
  /// Creates a run that [started] then, with the time on each step.
  RehearsalRun({required this.started, Map<String, Duration>? steps})
    : steps = steps ?? {};

  /// Reads a run from the JSON [toJson] writes.
  factory RehearsalRun.fromJson(Map<String, Object?> json) => RehearsalRun(
    started: DateTime.parse(json["started"]! as String),
    steps: {
      for (final MapEntry(:key, :value)
          in (json["seconds"]! as Map<String, Object?>).entries)
        key: (value! as num).seconds,
    },
  );

  /// When the run started.
  final DateTime started;

  /// The time spent on each step, by step key.
  final Map<String, Duration> steps;

  /// The run as JSON, as the rehearsals file stores it.
  Map<String, Object?> toJson() => {
    "started": started.toIso8601String(),
    "seconds": {
      for (final MapEntry(:key, :value) in steps.entries)
        key: value.inMilliseconds / 1000,
    },
  };
}

/// The plan of a deck: its [total] time and every step in order, with what
/// a report needs to name it.
class DeckPlan {
  /// Creates a plan of [steps], with the [total] time when one is planned.
  DeckPlan({required this.steps, this.total});

  /// Reads a plan from the JSON [toJson] writes.
  factory DeckPlan.fromJson(Map<String, Object?> json) => DeckPlan(
    total: switch (json["totalSeconds"]) {
      final num seconds => seconds.seconds,
      _ => null,
    },
    steps: [
      for (final step in json["steps"]! as List)
        PlannedStep.fromJson(step as Map<String, Object?>),
    ],
  );

  /// The deck's `Deck.plannedDuration`.
  final Duration? total;

  /// Every step of the deck, in order.
  final List<PlannedStep> steps;

  /// Whether the deck plans any time at all.
  bool get hasPlan =>
      total != null || steps.any((step) => step.planned != null);

  /// The time each step may take, in the order of [steps]: its plan, or an
  /// equal share of what [total] leaves for the steps without one.
  late final List<Duration> budgets = () {
    final planned = steps.fold(
      Duration.zero,
      (sum, step) => sum + (step.planned ?? Duration.zero),
    );
    final unplanned = steps.where((step) => step.planned == null).length;
    final left = (total ?? Duration.zero) - planned;
    final share = unplanned == 0 || left.isNegative
        ? Duration.zero
        : left ~/ unplanned;
    return [for (final step in steps) step.planned ?? share];
  }();

  /// When in the talk the step at [slide] and [stage] should start and end
  /// by the [budgets], or `null` when this plan has no such step.
  ({Duration start, Duration end})? windowOf(int slide, int stage) {
    var start = Duration.zero;
    for (final (index, step) in steps.indexed) {
      if (step.slide == slide && step.stage == stage) {
        return (start: start, end: start + budgets[index]);
      }
      start += budgets[index];
    }
    return null;
  }

  /// The plan as JSON, as the rehearsals file stores it.
  Map<String, Object?> toJson() => {
    if (total case final total?) "totalSeconds": total.inSeconds,
    "steps": [for (final step in steps) step.toJson()],
  };
}

/// One step of a [DeckPlan].
@immutable
class PlannedStep {
  /// Creates a planned step.
  const PlannedStep({
    required this.key,
    required this.slide,
    required this.stage,
    this.planned,
    this.firstNote,
  });

  /// Reads a step from the JSON [toJson] writes.
  factory PlannedStep.fromJson(Map<String, Object?> json) => PlannedStep(
    key: json["key"]! as String,
    slide: json["slide"]! as int,
    stage: json["stage"]! as int,
    planned: switch (json["plannedSeconds"]) {
      final num seconds => seconds.seconds,
      _ => null,
    },
    firstNote: json["firstNote"] as String?,
  );

  /// The step's key: the key of its stage (`Playthrough.stageKey`), such
  /// as `Launch/liftoff`.
  final String key;

  /// The slide and stage, counting from 0.
  final int slide;

  /// The stage within the slide, counting from 0.
  final int stage;

  /// The time planned for the step, if any.
  final Duration? planned;

  /// The first speaker note of the step, to name it in reports.
  final String? firstNote;

  /// The step as JSON, as the rehearsals file stores it.
  Map<String, Object?> toJson() => {
    "key": key,
    "slide": slide,
    "stage": stage,
    if (planned case final planned?) "plannedSeconds": planned.inSeconds,
    "firstNote": ?firstNote,
  };
}
