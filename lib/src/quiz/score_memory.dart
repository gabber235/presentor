import "dart:convert";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/platform/saved_files.dart";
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
  /// Reading never fails. A missing file reads as nothing, and so does one
  /// that is broken or from a newer Presentor. Before such a file, or one from
  /// before awards had ids, is replaced, it gets `.old` after its name.
  const factory ScoreMemory.userFile(String name) = _UserFileScoreMemory;

  /// Remembers the awards in the file at [path], such as one a test makes,
  /// as [ScoreMemory.userFile] does.
  const factory ScoreMemory.file(String path) = _FileScoreMemory;

  /// Does not remember anything.
  static const ScoreMemory none = _NoScoreMemory();

  /// What is remembered, or `null` when there is nothing.
  ScoreRecord? read();

  /// Remembers [record], replacing what was remembered before.
  ///
  /// Throws an [Exception] when it cannot, and leaves what was remembered. A
  /// [ScoreKeeper] tells the presenter and tries again at the next change.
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
    try {
      final text = readSaved(path);
      return text == null ? null : ScoreRecord.fromJson(jsonDecode(text));
    } on Exception catch (error) {
      debugPrint(
        "Presentor: the scores in $path cannot be read ($error). The show "
        "starts without them, and the file gets .old after its name once a "
        "score changes.",
      );
      return null;
    }
  }

  @override
  void write(ScoreRecord record) {
    final path = _path;
    if (path == null) return;
    const encoder = JsonEncoder.withIndent("  ");
    replaceKnown(path, encoder.convert(record.toJson()), isKnown: _isCurrent);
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
    return folder == null ? null : "$folder/scores/${savedNameOf(name)}.json";
  }
}
