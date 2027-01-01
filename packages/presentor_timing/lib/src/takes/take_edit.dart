import "package:meta/meta.dart";
import "package:presentor_timing/src/takes/take_json.dart";

/// One decision of an editor about a take. Times are on the clock of the
/// performance, so an edit means the same whatever other edits there are.
@immutable
sealed class TakeEdit {
  const TakeEdit();

  /// Reads what [toJson] wrote.
  ///
  /// Throws a [FormatException] for anything else.
  factory TakeEdit.fromJson(Object? value) {
    final json = TakeJson.of(value, "An edit");
    return switch (json.read<String>("edit")) {
      "trim" => TrimTake(json.time("fromUs"), json.time("toUs")),
      "cutVisit" => CutVisit(json.read("visit")),
      "retimeVisit" => RetimeVisit(json.read("visit"), json.time("lengthUs")),
      "moveOutcome" => MoveOutcome(json.read("outcome"), json.time("toUs")),
      "dropOutcome" => DropOutcome(json.read("outcome")),
      "replaceOutcome" => ReplaceOutcome(
        json.read("outcome"),
        json.object("result").json,
      ),
      "keepOutcome" => KeepOutcome(json.read("outcome")),
      "retarget" => RetargetCorrection(
        json.read("outcome"),
        json.read("target"),
      ),
      final edit => throw FormatException('Unknown edit "$edit"'),
    };
  }

  /// What it decides about: the trim, a visit or an outcome. Of two edits
  /// about the same, the later one can undo what the earlier one was for.
  String get subject => switch (this) {
    TrimTake() => "trim",
    CutVisit(:final visit) || RetimeVisit(:final visit) => "visit $visit",
    MoveOutcome(:final outcome) ||
    DropOutcome(:final outcome) ||
    ReplaceOutcome(:final outcome) ||
    KeepOutcome(:final outcome) ||
    RetargetCorrection(:final outcome) => "outcome $outcome",
  };

  /// This edit as JSON, for [TakeEdit.fromJson].
  Map<String, Object?> toJson();
}

/// Changes the chosen result while preserving the original recording.
final class ReplaceOutcome extends TakeEdit {
  /// Uses [result] for the outcome in this edit branch.
  const ReplaceOutcome(this.outcome, this.result);

  /// The accepted outcome.
  final String outcome;

  /// The edited versioned JSON result.
  final Map<String, Object?> result;

  @override
  Map<String, Object?> toJson() => {
    "edit": "replaceOutcome",
    "outcome": outcome,
    "result": result,
  };
}

/// Plays only the part between two moments.
final class TrimTake extends TakeEdit {
  /// Plays from [from] until [to].
  ///
  /// Throws a [FormatException] when that leaves nothing.
  TrimTake(this.from, this.to) {
    if (from.isNegative || to <= from) {
      throw const FormatException(
        "A trim keeps at least a moment of the performance",
      );
    }
  }

  /// The first moment that plays.
  final Duration from;

  /// The moment it stops before.
  final Duration to;

  @override
  Map<String, Object?> toJson() => {
    "edit": "trim",
    "fromUs": from.inMicroseconds,
    "toUs": to.inMicroseconds,
  };
}

/// Leaves a visit out, such as a digression. Coming back to a stage is
/// another visit, which keeps the time it had.
final class CutVisit extends TakeEdit {
  /// Leaves [visit] out.
  const CutVisit(this.visit);

  /// The id of the visit.
  final String visit;

  @override
  Map<String, Object?> toJson() => {"edit": "cutVisit", "visit": visit};
}

/// Plays a visit faster or slower. Its motion follows; sounds start with
/// their cues and keep their own speed.
final class RetimeVisit extends TakeEdit {
  /// Has all of [visit] last [length].
  ///
  /// Throws a [FormatException] for a length of nothing.
  RetimeVisit(this.visit, this.length) {
    if (length <= Duration.zero) {
      throw const FormatException("A visit lasts longer than nothing");
    }
  }

  /// The id of the visit.
  final String visit;

  /// How long the whole visit lasts.
  final Duration length;

  @override
  Map<String, Object?> toJson() => {
    "edit": "retimeVisit",
    "visit": visit,
    "lengthUs": length.inMicroseconds,
  };
}

/// Has an outcome happen at another moment, with the result it had.
final class MoveOutcome extends TakeEdit {
  /// Moves [outcome] to [to].
  const MoveOutcome(this.outcome, this.to);

  /// The id of the outcome.
  final String outcome;

  /// The moment of the performance it moves to.
  final Duration to;

  @override
  Map<String, Object?> toJson() => {
    "edit": "moveOutcome",
    "outcome": outcome,
    "toUs": to.inMicroseconds,
  };
}

/// Plays the take as if an outcome was never accepted.
final class DropOutcome extends TakeEdit {
  /// Leaves [outcome] out.
  const DropOutcome(this.outcome);

  /// The id of the outcome.
  final String outcome;

  @override
  Map<String, Object?> toJson() => {"edit": "dropOutcome", "outcome": outcome};
}

/// Lets an outcome hold although the visit it was accepted in is cut.
final class KeepOutcome extends TakeEdit {
  /// Keeps [outcome].
  const KeepOutcome(this.outcome);

  /// The id of the outcome.
  final String outcome;

  @override
  Map<String, Object?> toJson() => {"edit": "keepOutcome", "outcome": outcome};
}

/// Has a correction take back another outcome.
final class RetargetCorrection extends TakeEdit {
  /// Has [outcome] correct [target].
  const RetargetCorrection(this.outcome, this.target);

  /// The id of the correction.
  final String outcome;

  /// The id of the outcome it takes back.
  final String target;

  @override
  Map<String, Object?> toJson() => {
    "edit": "retarget",
    "outcome": outcome,
    "target": target,
  };
}
