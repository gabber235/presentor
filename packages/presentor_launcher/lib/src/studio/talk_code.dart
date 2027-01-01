import "package:flutter/foundation.dart";

/// A line of the code of a talk.
@immutable
class CodeLine {
  /// Line [line], from 1, of [file], a path in the talk's folder.
  const CodeLine(this.file, this.line);

  /// The file, relative to the talk's folder.
  final String file;

  /// The line, from 1.
  final int line;

  @override
  String toString() => "$file:$line";

  @override
  bool operator ==(Object other) =>
      other is CodeLine && other.file == file && other.line == line;

  @override
  int get hashCode => Object.hash(file, line);
}

/// The code of the talk that is open, where it runs from source.
abstract interface class TalkCode {
  /// The first line that names the sound [name], or null when no line writes
  /// it out, such as for a sound a shared package plays.
  Future<CodeLine?> lineNaming(String name);

  /// Opens the file of [line] in the app this computer has for it, and
  /// returns whether one did.
  Future<bool> open(CodeLine line);
}
