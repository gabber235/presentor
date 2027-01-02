import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/presentor_timing.dart";

/// Says on stderr how far a run is while it goes on: in one line that changes
/// on a terminal, and now and then in a new one elsewhere, such as for an agent.
class RunProgress {
  RunProgress._(this._folder) {
    _timer = Timer.periodic(_isLive ? 250.ms : 1.seconds, (_) => _look());
  }

  /// Follows the run that works in [folder].
  factory RunProgress.of(Directory folder) => RunProgress._(folder);

  final Directory _folder;
  final _since = Stopwatch()..start();
  late final Timer _timer;
  Duration _told = Duration.zero;
  ({Duration at, int done})? _first;
  var _shown = 0;
  String? _last;

  static final _isLive = stderr.hasTerminal;

  /// How long to stay silent between two lines that cannot change, and before
  /// saying the same again.
  static final _between = 15.seconds;
  static final _beforeSame = 1.minutes;

  /// Stops, and clears the line.
  void end() {
    _timer.cancel();
    if (_isLive && _shown > 0) stderr.write("\r${" " * _shown}\r");
  }

  void _look() {
    final silent = _since.elapsed - _told;
    if (!_isLive && silent < _between) return;
    final line = _line;
    if (!_isLive && line == _last && silent < _beforeSame) return;
    _told = _since.elapsed;
    _last = line;
    if (!_isLive) return stderr.writeln(line);
    stderr.write("\r${line.padRight(_shown)}");
    _shown = line.length;
  }

  String get _line {
    if (_read(FilmProgress.file) case final Object json) {
      if (FilmProgress.of(json) case final film?) return _ofFilm(film);
    }
    final shared = p.join(_folder.path, FilmProgress.shared);
    if (_read(p.join(FilmProgress.shared, CheckProgress.file))
        case final Map<String, Object?> json) {
      final CheckProgress(:doing, :total) = CheckProgress.fromJson(json);
      return "$doing${_left(_doneIn(Directory(shared)), total)}";
    }
    if (File(p.join(shared, FilmProgress.began)).existsSync()) {
      return "playing the talk";
    }
    return "getting the talk ready, which takes minutes the first time";
  }

  String _ofFilm(FilmProgress film) => switch (film.step) {
    FilmStep.timing => "playing the talk",
    FilmStep.seeking => "playing up to the start of the film",
    FilmStep.drawing =>
      "drawing frame ${film.frame} of ${film.total}"
          "${_left(film.frame, film.total)}",
    FilmStep.finishing => "joining the film",
  };

  /// How long the rest takes at the pace so far, once that is known.
  String _left(int done, int total) {
    final now = _since.elapsed;
    final first = _first ??= (at: now, done: done);
    final did = done - first.done;
    if (did <= 0 || done >= total) return "";
    final rest = (now - first.at) * ((total - done) / did);
    return rest < 2.minutes
        ? ", about ${rest.inSeconds + 1} s left"
        : ", about ${(rest.inSeconds / 60).ceil()} min left";
  }

  static int _doneIn(Directory shared) {
    var done = 0;
    for (final file in shared.listSync().whereType<File>()) {
      if (!_isNote.hasMatch(p.basename(file.path))) continue;
      try {
        done += int.tryParse(file.readAsStringSync()) ?? 0;
      } on FileSystemException {
        continue;
      }
    }
    return done;
  }

  /// A note in its place, and not one that is still being written.
  static final _isNote = RegExp("^\\d+\\${CheckProgress.done}\$");

  Object? _read(String name) {
    try {
      return jsonDecode(File(p.join(_folder.path, name)).readAsStringSync());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }
}
