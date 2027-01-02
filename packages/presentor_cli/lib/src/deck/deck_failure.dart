import "dart:io";

import "package:presentor_cli/src/command_exception.dart";

/// Why a run of a command that looks at slides failed: [reason], in the words of what went
/// wrong, before the name of the file with the whole log.
class DeckFailure extends CommandException {
  /// The run of [command] that failed for [reason], with its [log].
  DeckFailure(String command, this.reason, {required File log, String? hint})
    : super(
        [
          "$command failed:",
          reason,
          ?hint,
          "The whole log is in ${log.path}",
        ].join("\n"),
      );

  /// What went wrong.
  final String reason;

  /// Finds why a run failed: what one of its workers [reported], or else the
  /// first error in [log], what `flutter test` printed, which has the
  /// warnings of a build around it.
  static String reasonIn(String log, {String? reported}) {
    if (reported != null) return reported.replaceFirst(_prefix, "").trim();
    final lines = log.trimRight().split("\n");
    return _compileError(lines) ??
        _loading(lines) ??
        _exception(lines) ??
        _said(lines) ??
        lines.skip(lines.length > 20 ? lines.length - 20 : 0).join("\n");
  }

  /// Whether [log] tells of Dart code that does not compile.
  static bool isInCode(String log) => _error.hasMatch(log);

  static final _prefix = RegExp(
    r"^Worker \d+ failed: ((Invalid argument\(s\)|Bad state): )?",
  );

  static final _error = RegExp(r"\.dart:\d+:\d+: Error: ");

  /// What Flutter puts before an error, which names a file nobody made.
  static final _ofTest = RegExp(
    r"^\s*Compilation failed for testPath=.*?_test\.dart: ",
  );

  static String? _compileError(List<String> lines) {
    final errors = [
      for (final (index, line) in lines.indexed)
        if (_error.hasMatch(line)) index,
    ];
    if (errors.isEmpty) return null;
    final first = errors.first;
    final next = errors.length > 1 ? errors[1] : lines.length;
    final excerpt = lines.sublist(first, next).take(3);
    final different = {
      for (final index in errors)
        lines[index].substring(lines[index].lastIndexOf(_error)),
    };
    final others = different.length - 1;
    return [
      excerpt.first.replaceFirst(_ofTest, ""),
      ...excerpt.skip(1),
      if (others > 0) "and $others more ${others == 1 ? "error" : "errors"}",
    ].join("\n");
  }

  /// What Flutter puts before what a file threw while it was loaded.
  static final _notLoaded = RegExp(r'^\s*Failed to load "[^"]*": ');

  static String? _loading(List<String> lines) {
    final start = lines.indexWhere(_notLoaded.hasMatch);
    if (start < 0) return null;
    return [
      lines[start].replaceFirst(_notLoaded, ""),
      ...lines.skip(start + 1).takeWhile((line) => line.trim().isNotEmpty),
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
