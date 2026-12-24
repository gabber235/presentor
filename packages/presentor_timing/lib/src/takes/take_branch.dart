import "dart:convert";

import "package:meta/meta.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_edit.dart";
import "package:presentor_timing/src/takes/take_json.dart";

/// A version of a take: the edits made to it, in steps that undo and redo.
/// The recording stays as it is.
@immutable
class TakeBranch {
  /// The version of [take] without any edit.
  TakeBranch.of(PerformanceTake take)
    : this._(
        take: take.id,
        records: take.records.length,
        revision: 0,
        steps: const [],
        undone: const [],
      );

  TakeBranch._({
    required this.take,
    required this.records,
    required this.revision,
    required List<List<TakeEdit>> steps,
    required List<List<TakeEdit>> undone,
  }) : steps = List.unmodifiable(steps),
       undone = List.unmodifiable(undone);

  /// Reads the version of [take] that [encode] wrote.
  ///
  /// Throws a [FormatException] for anything else, and for edits made to
  /// another recording.
  factory TakeBranch.decode(String text, PerformanceTake take) {
    final json = TakeJson.of(jsonDecode(text), "The edits");
    final schema = json.read<int>("presentorTakeEdits");
    if (schema != _schema) {
      throw FormatException(
        "The edits have format $schema and this Presentor reads $_schema",
      );
    }
    if (json.read<String>("take") != take.id ||
        json.read<int>("records") != take.records.length) {
      throw const FormatException("The edits belong to another recording");
    }
    final revision = json.read<int>("revision");
    if (revision < 0) throw const FormatException('"revision" is negative');
    List<List<TakeEdit>> steps(String name) => [
      for (final step in json.read<List<Object?>>(name))
        if (step is List)
          [for (final edit in step) TakeEdit.fromJson(edit)]
        else
          throw FormatException('"$name" holds something that is no step'),
    ];
    return TakeBranch._(
      take: take.id,
      records: take.records.length,
      revision: revision,
      steps: steps("steps"),
      undone: steps("undone"),
    );
  }

  static const _schema = 1;

  /// The id of the take.
  final String take;

  /// How many records the take had, so edits never land on another one.
  final int records;

  /// Goes up with every change, so a store can tell that someone else saved
  /// in between.
  final int revision;

  /// The edits that hold, a step per decision.
  final List<List<TakeEdit>> steps;

  /// The steps that were undone, the last undone last.
  final List<List<TakeEdit>> undone;

  /// The edits that hold, in order.
  Iterable<TakeEdit> get edits => steps.expand((step) => step);

  /// This version with [step] added. What was undone is gone.
  TakeBranch adding(List<TakeEdit> step) =>
      step.isEmpty ? this : _next([...steps, List.unmodifiable(step)], []);

  /// This version without its last step, or itself without any.
  TakeBranch undo() => steps.isEmpty
      ? this
      : _next(steps.sublist(0, steps.length - 1), [...undone, steps.last]);

  /// This version with the step undone last, or itself without one.
  TakeBranch redo() => undone.isEmpty
      ? this
      : _next([...steps, undone.last], undone.sublist(0, undone.length - 1));

  TakeBranch _next(List<List<TakeEdit>> steps, List<List<TakeEdit>> undone) =>
      TakeBranch._(
        take: take,
        records: records,
        revision: revision + 1,
        steps: steps,
        undone: undone,
      );

  /// This version as text, for [TakeBranch.decode].
  String encode() {
    List<Object?> json(List<List<TakeEdit>> steps) => [
      for (final step in steps) [for (final edit in step) edit.toJson()],
    ];
    return "${const JsonEncoder.withIndent("  ").convert({"presentorTakeEdits": _schema, "take": take, "records": records, "revision": revision, "steps": json(steps), "undone": json(undone)})}\n";
  }
}
