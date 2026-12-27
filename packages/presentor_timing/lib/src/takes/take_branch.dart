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
  factory TakeBranch.decode(String text, PerformanceTake take) =>
      TakeBranch.of(take).decodeSibling(text);

  /// Reads another version of the same recording that [encode] wrote.
  ///
  /// Throws a [FormatException] for anything else.
  TakeBranch decodeSibling(String text) {
    final json = TakeJson.of(jsonDecode(text), "The edits");
    final schema = json.read<int>("presentorTakeEdits");
    if (schema != _schema) {
      throw FormatException(
        "The edits have format $schema and this Presentor reads $_schema",
      );
    }
    if (json.read<String>("take") != take ||
        json.read<int>("records") != records) {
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
      take: take,
      records: records,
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

  /// What was done since [base] was this version: the steps of it that do not
  /// hold any more and those that came instead.
  TakeBranchChange since(TakeBranch base) {
    var same = 0;
    while (same < steps.length &&
        same < base.steps.length &&
        _isSame(steps[same], base.steps[same])) {
      same++;
    }
    return TakeBranchChange(
      undone: base.steps.sublist(same),
      added: steps.sublist(same),
    );
  }

  /// This version with [change] made to it, or null when nothing of that can
  /// be. Steps are only undone while they are still the last ones here, so
  /// this never takes back a decision someone else made since.
  TakeBranch? replaying(TakeBranchChange change) {
    final undone = change.undone;
    final from = steps.length - undone.length;
    final undoes =
        undone.isNotEmpty &&
        from >= 0 &&
        undone.indexed.every((step) => _isSame(steps[from + step.$1], step.$2));
    if (!undoes && change.added.isEmpty) return null;
    var next = this;
    if (undoes) {
      for (final _ in undone) {
        next = next.undo();
      }
    }
    return change.added.fold(next, (branch, step) => branch!.adding(step));
  }

  static bool _isSame(List<TakeEdit> a, List<TakeEdit> b) =>
      jsonEncode(_json([a])) == jsonEncode(_json([b]));

  static List<Object?> _json(List<List<TakeEdit>> steps) => [
    for (final step in steps) [for (final edit in step) edit.toJson()],
  ];

  /// This version as text, for [TakeBranch.decode].
  String encode() {
    final text = const JsonEncoder.withIndent("  ").convert({
      "presentorTakeEdits": _schema,
      "take": take,
      "records": records,
      "revision": revision,
      "steps": _json(steps),
      "undone": _json(undone),
    });
    return "$text\n";
  }
}

/// What one editor did to a [TakeBranch] ([TakeBranch.since]), to compare
/// with what another did and to do again on their version
/// ([TakeBranch.replaying]).
@immutable
class TakeBranchChange {
  /// Takes [undone] back and adds [added].
  const TakeBranchChange({required this.undone, required this.added});

  /// The steps that do not hold any more, in the order they were made.
  final List<List<TakeEdit>> undone;

  /// The steps that came instead.
  final List<List<TakeEdit>> added;

  /// Whether nothing was done.
  bool get isEmpty => undone.isEmpty && added.isEmpty;

  Set<String> get _subjects => {
    for (final step in [...undone, ...added])
      for (final edit in step) edit.subject,
  };

  /// Whether this decides about something [other] decided about too, so
  /// making both leaves only the last.
  bool overlaps(TakeBranchChange other) =>
      _subjects.intersection(other._subjects).isNotEmpty;
}
