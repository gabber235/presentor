import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

/// What a run of `presentor deck` found, as it wrote it.
class DeckReport {
  /// A report that reads as [text] and holds [json].
  const DeckReport({this.text = "", this.json = const {}});

  /// Reads the report in [folder], with every path below [folder] as it is
  /// below [placed], where the files go.
  factory DeckReport.read(Directory folder, {Directory? placed}) {
    String read(String extension) =>
        File(p.join(folder.path, "$name.$extension")).readAsStringSync();
    Object? moved(Object? value) => switch (value) {
      final String text when placed != null => text.replaceAll(
        folder.path,
        placed.path,
      ),
      final List<Object?> values => [for (final value in values) moved(value)],
      final Map<Object?, Object?> values => <String, Object?>{
        for (final MapEntry(:key, :value) in values.entries)
          "$key": moved(value),
      },
      _ => value,
    };
    return DeckReport(
      text: moved(read("txt"))! as String,
      json: moved(jsonDecode(read("json")))! as Map<String, Object?>,
    );
  }

  /// The name of the files that hold a report, without their extension.
  static const name = "report";

  /// The report for a person or an agent to read.
  final String text;

  /// The report as data.
  final Map<String, Object?> json;

  /// How many problems the run found, for a command that looks for them, such
  /// as `check`, and otherwise 0.
  int get problems => json["problems"] as int? ?? 0;

  /// The report as `report.json` holds it.
  String get jsonText => const JsonEncoder.withIndent("  ").convert(json);

  /// Writes the report into [folder].
  void write(Directory folder) {
    File(p.join(folder.path, "$name.txt")).writeAsStringSync(text);
    File(p.join(folder.path, "$name.json")).writeAsStringSync(jsonText);
  }
}
