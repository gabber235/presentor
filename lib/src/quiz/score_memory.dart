import "dart:convert";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/platform/files.dart";
import "package:presentor/src/platform/settings_folder.dart";

/// What a show does with the scores its [ScoreMemory] kept of the last one.
enum ScoreStart {
  /// Starts without points, so a rehearsal does not count in the show. Until
  /// the first point is given, the presenter can bring the last scores back,
  /// such as after a crash.
  fresh,

  /// Goes on with the last scores, for a quiz that runs over several shows.
  lastScores,
}

/// Remembers the awards of a deck, so its scores survive a crash or a
/// restart of the app in the middle of a show.
abstract class ScoreMemory {
  /// Creates a score memory.
  const ScoreMemory();

  /// Remembers the awards in a file named after [name] in the settings
  /// folder of the user, in debug and release builds alike.
  ///
  /// Use a different [name] for every deck; [Deck] uses its title. The
  /// memory is not used on the web or under `flutter test`.
  ///
  /// Reading and writing never fail. A missing file reads as nothing, and so
  /// does one that is broken or from a newer Presentor. Before such a file,
  /// or one from before awards had ids, is replaced, it is copied beside
  /// itself with `.old` after its name.
  const factory ScoreMemory.userFile(String name) = _UserFileScoreMemory;

  /// Remembers the awards in the file at [path], such as one a test makes,
  /// as [ScoreMemory.userFile] does.
  const factory ScoreMemory.file(String path) = _FileScoreMemory;

  /// Does not remember anything.
  static const ScoreMemory none = _NoScoreMemory();

  /// What is remembered, or `null` when there is nothing.
  ScoreRecord? read();

  /// Remembers [record], replacing what was remembered before.
  void write(ScoreRecord record);
}

class _NoScoreMemory extends ScoreMemory {
  const _NoScoreMemory();

  @override
  ScoreRecord? read() => null;

  @override
  void write(ScoreRecord record) {}
}

abstract class _JsonScoreMemory extends ScoreMemory {
  const _JsonScoreMemory();

  String? get _path;

  @override
  ScoreRecord? read() {
    final path = _path;
    if (path == null) return null;
    final text = readTextSync(path);
    if (text == null) return null;
    try {
      return ScoreRecord.fromJson(jsonDecode(text));
    } on FormatException catch (error) {
      debugPrint(
        "Presentor: the scores in $path cannot be read (${error.message}). "
        "The show starts without them, and the file is kept as $path.old "
        "once a score changes.",
      );
      return null;
    }
  }

  @override
  void write(ScoreRecord record) {
    final path = _path;
    if (path == null) return;
    final before = readTextSync(path);
    if (before != null && !_isCurrent(before)) {
      writeTextSync(_freeBackup(path), before);
    }
    const encoder = JsonEncoder.withIndent("  ");
    writeTextSync(path, encoder.convert(record.toJson()));
  }

  static bool _isCurrent(String text) {
    try {
      final json = jsonDecode(text);
      ScoreRecord.fromJson(json);
      return json is Map && json["version"] == 2;
    } on FormatException {
      return false;
    }
  }

  static String _freeBackup(String path) {
    var backup = "$path.old";
    for (var number = 2; readTextSync(backup) != null; number++) {
      backup = "$path.old$number";
    }
    return backup;
  }
}

class _FileScoreMemory extends _JsonScoreMemory {
  const _FileScoreMemory(this._file);

  final String _file;

  @override
  String get _path => _file;
}

class _UserFileScoreMemory extends _JsonScoreMemory {
  const _UserFileScoreMemory(this.name);

  final String name;

  @override
  String? get _path {
    final folder = userSettingsFolder;
    if (folder == null) return null;
    final file = name.replaceAll(RegExp("[^A-Za-z0-9._-]+"), "_");
    return "$folder/scores/$file.json";
  }
}
