import "dart:convert";

import "package:meta/meta.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_json.dart";

/// The version of the take files this Presentor writes and reads.
const takeSchema = 1;

/// Something wrong with a take's file.
@immutable
class TakeProblem {
  /// [message] about [line] of the file, counted from 1.
  const TakeProblem(this.message, {this.line, this.isDamage = true});

  /// What is wrong and what was done about it, for the editor.
  final String message;

  /// The line of the file, or null for the file as a whole.
  final int? line;

  /// Whether part of the performance is lost or unsure, so the take is not
  /// exported as if it were whole.
  final bool isDamage;

  @override
  String toString() => line == null ? message : "Line $line: $message";
}

/// What a take's file holds: the [take], or null when it cannot be read at
/// all, and the [problems] found.
typedef TakeReading = ({PerformanceTake? take, List<TakeProblem> problems});

/// The first line of a take's file.
String encodeTakeHeader(TakeManifest manifest) =>
    "${jsonEncode({"presentorTake": takeSchema, "manifest": manifest.toJson()})}\n";

/// Reads just the manifest before choosing the renderer for this recording.
TakeManifest readTakeHeader(String line) {
  final header = TakeJson.of(jsonDecode(line), "The first line");
  final schema = header.read<int>("presentorTake");
  if (schema != takeSchema) {
    throw FormatException(
      "The recording has format $schema and this Presentor reads $takeSchema",
    );
  }
  return TakeManifest.fromJson(header.json["manifest"]);
}

/// The lines that add [records] to a take's file, closed by a line that says
/// they are whole. Write them in one go: what comes after the last closing
/// line does not count.
String encodeTakeBatch(List<TakeRecord> records) {
  final lines = [for (final record in records) jsonEncode(record.toJson())];
  return "${[
    ...lines,
    jsonEncode({"records": lines.length, "sum": _sumOf(lines)}),
  ].join("\n")}\n";
}

final _lineEnd = "\n".codeUnitAt(0);

int _sumOf(List<String> lines) {
  var (a, b) = (1, 0);
  for (final byte in utf8.encode(lines.join("\n"))) {
    a = (a + byte) % 65521;
    b = (b + a) % 65521;
  }
  return b * 65536 + a;
}

/// Reads the [bytes] of a take's file, checking its form and that its records
/// agree with each other. A record that does not fit is left out and told,
/// never guessed at. What comes after the last whole line was cut off while it
/// was written, perhaps within a letter, and does not count.
TakeReading readTakeLog(List<int> bytes) {
  final problems = <TakeProblem>[];
  TakeReading unreadable(String message) =>
      (take: null, problems: [TakeProblem(message, line: 1)]);

  final whole = bytes.lastIndexOf(_lineEnd) + 1;
  if (whole == 0) {
    return unreadable(
      "This is no recording of a performance: it has no first line",
    );
  }
  final header = bytes.indexOf(_lineEnd);
  final TakeManifest manifest;
  try {
    manifest = readTakeHeader(utf8.decode(bytes.sublist(0, header)));
  } on FormatException catch (error) {
    return unreadable("The recording cannot be read: ${error.message}");
  }

  final lines = utf8
      .decode(bytes.sublist(0, whole - 1), allowMalformed: true)
      .split("\n");
  final check = _RecordCheck(problems);
  var batch = <(int, String, Object?)>[];
  for (final (index, line) in lines.indexed.skip(1)) {
    final Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      batch.add((index + 1, line, null));
      continue;
    }
    if (json is! Map || !json.containsKey("sum")) {
      batch.add((index + 1, line, json));
      continue;
    }
    final written = [for (final (_, line, _) in batch) line];
    if (json["records"] != batch.length || json["sum"] != _sumOf(written)) {
      problems.add(
        TakeProblem(
          "The ${batch.length} lines before this one changed after they were "
          "written and are left out",
          line: index + 1,
        ),
      );
    } else {
      for (final (line, _, json) in batch) {
        check.add(line, json);
      }
    }
    batch = [];
  }
  if (batch.isNotEmpty || whole < bytes.length) {
    problems.add(
      const TakeProblem(
        "The recording was cut off while it was saved; it plays until the "
        "last whole save",
        isDamage: false,
      ),
    );
  }
  final take = PerformanceTake(manifest, check.records);
  if (take.visits.isEmpty) {
    return (
      take: null,
      problems: [
        ...problems,
        const TakeProblem("The recording shows no stage"),
      ],
    );
  }
  if (!take.isClosed) {
    problems.add(
      const TakeProblem(
        "The recording was not stopped, such as by a crash, and ends at the "
        "last thing it saved",
        isDamage: false,
      ),
    );
  }
  return (take: take, problems: List.unmodifiable(problems));
}

/// Takes records one by one, each only when it fits the ones before it.
class _RecordCheck {
  _RecordCheck(this.problems);

  final List<TakeProblem> problems;
  final records = <TakeRecord>[];
  final _visits = <String>{};
  final _outcomes = <String>{};
  final _deliveries = <String>{};

  void add(int line, Object? json) {
    final TakeRecord record;
    try {
      record = TakeRecord.fromJson(json);
    } on FormatException catch (error) {
      problems.add(TakeProblem("${error.message}. Left out", line: line));
      return;
    }
    if (_problemOf(record) case final problem?) {
      problems.add(TakeProblem("$problem. Left out", line: line));
      return;
    }
    switch (record) {
      case TakeVisit(:final id):
        _visits.add(id);
      case TakeOutcome(:final id, :final delivery):
        _outcomes.add(id);
        if (delivery != null) _deliveries.add(delivery);
      case _:
    }
    records.add(record);
  }

  String? _problemOf(TakeRecord record) {
    final last = records.lastOrNull;
    if (last is TakeEnd) return "It comes after the end of the performance";
    if (last != null && record.order <= last.order) {
      return "Its order ${record.order} does not follow ${last.order}";
    }
    if (last != null && record.at < last.at) {
      return "It is earlier than the record before it";
    }
    String? unknownVisit(String id) =>
        _visits.contains(id) ? null : "It belongs to the unknown visit $id";
    String? unknownOutcome(String? id) => id == null || _outcomes.contains(id)
        ? null
        : "It refers to $id, which was not accepted before it";
    return switch (record) {
      TakeVisit(:final id, :final resumes) =>
        _visits.contains(id)
            ? "The visit $id is there twice"
            : resumes == null
            ? null
            : unknownVisit(resumes),
      TakeLocal(:final visit) || TakeCue(:final visit) => unknownVisit(visit),
      TakeOutcome(:final id) when _outcomes.contains(id) =>
        "The outcome $id is there twice",
      TakeOutcome(:final delivery?) when _deliveries.contains(delivery) =>
        "It repeats the delivery $delivery",
      TakeOutcome(:final visit, :final corrects) =>
        unknownVisit(visit) ?? unknownOutcome(corrects),
      TakeCancel(:final target) => unknownOutcome(target),
      TakePause() || TakeLiveOnly() || TakeEnd() => null,
    };
  }
}
