import "dart:io";

import "package:presentor_cli/src/command_exception.dart";

/// Why a run of `presentor deck` failed: [reason], in the words of what went
/// wrong, before the name of the file with the whole log.
class DeckFailure extends CommandException {
  /// The run of [command] that failed for [reason], with its [log].
  DeckFailure(String command, this.reason, {required File log, String? hint})
    : super(
        [
          "deck $command failed:",
          reason,
          ?hint,
          "The whole log is in ${log.path}",
        ].join("\n"),
      );

  /// What went wrong.
  final String reason;

  /// Finds why a run failed: what one of its workers [reported], or else the
  /// first error in [log], what `flutter test` printed, which has the
  /// warnings of a build around it. A worker that only knows how many
  /// errors there were is passed over for the first of them in the log.
  static String reasonIn(String log, {String? reported}) {
    final lines = log.trimRight().split("\n");
    if (reported != null) {
      final counted = reported.contains(_several) ? _exception(lines) : null;
      return counted ?? reported.replaceFirst(_prefix, "").trim();
    }
    return _compileError(lines) ??
        _exception(lines) ??
        _said(lines) ??
        lines.skip(lines.length > 20 ? lines.length - 20 : 0).join("\n");
  }

  static final _prefix = RegExp(
    r"^Worker \d+ failed: ((Invalid argument\(s\)|Bad state): )?",
  );

  static final _several = RegExp(r"Multiple exceptions \(\d+\) were detected");

  static final _error = RegExp(r"\.dart:\d+:\d+: Error: ");

  static String? _compileError(List<String> lines) {
    final errors = [
      for (final (index, line) in lines.indexed)
        if (_error.hasMatch(line)) index,
    ];
    if (errors.isEmpty) return null;
    final first = errors.first;
    final next = errors.length > 1 ? errors[1] : lines.length;
    final excerpt = lines.sublist(first, next).take(3);
    final others = errors.length - 1;
    return [
      ...excerpt,
      if (others > 0) "and $others more ${others == 1 ? "error" : "errors"}",
    ].join("\n");
  }

  static String? _exception(List<String> lines) {
    final start = lines.indexWhere((line) => line.contains("EXCEPTION CAUGHT"));
    if (start < 0) return null;
    final block = lines
        .skip(start + 1)
        .skipWhile((line) => line.startsWith("The following "))
        .takeWhile((line) => line.trim().isNotEmpty);
    return block.isEmpty ? null : block.join("\n");
  }

  static String? _said(List<String> lines) {
    final start = lines.indexWhere((line) => line.startsWith("Error: "));
    if (start < 0) return null;
    return lines
        .skip(start)
        .takeWhile((line) => line.trim().isNotEmpty)
        .take(10)
        .join("\n");
  }
}
