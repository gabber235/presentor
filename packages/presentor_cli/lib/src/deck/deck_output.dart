import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Where the runs of one command on one talk put what they make.
///
/// Every run works in a folder of its own and moves what it made to
/// [results] once it is done, so runs side by side do not break each other
/// and a run that fails leaves the pictures of the last good one.
class DeckOutput {
  /// The output for [talk] in [folder], that of a command.
  DeckOutput(this.folder, this.talk);

  /// The folder of the command's output for every talk, such as `build/shoot`.
  final Directory folder;

  /// The name of the talk.
  final String talk;

  /// Where a person finds what the last run made.
  Directory get results => Directory(p.join(folder.path, talk));

  /// The whole log of the last run that failed.
  File get log => File(p.join(folder.path, "$talk.log"));

  File get _index => File(p.join(results.path, ".placed.json"));

  /// A new run, after removing what stopped runs left, or the latest stopped
  /// film that is [madeOf] the same and answered the same [question], with the
  /// stretches that were done.
  DeckWork start({String? question, String? madeOf}) => _exclusive(() {
    final left = _left();
    final same = question == null || madeOf == null
        ? null
        : left
              .where((work) => work._answers(question, madeOf: madeOf))
              .lastOrNull;
    for (final work in left) {
      if (work != same) work.remove();
    }
    if (same != null) return same.._keepStretches();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return DeckWork._(
      Directory(p.join(folder.path, ".$talk-$pid-$stamp"))..createSync(),
      this,
    );
  });

  /// The runs that no process works on any more, oldest first.
  List<DeckWork> _left() {
    final folders = <int, Directory>{};
    for (final entity in folder.listSync().whereType<Directory>()) {
      final name = RegExp(
        "^\\.$talk-([0-9]+)-([0-9]+)\$",
      ).firstMatch(p.basename(entity.path));
      if (name == null || name[1] == "$pid") continue;
      folders[int.parse(name[2]!)] = entity;
    }
    final left = <DeckWork>[];
    for (final stamp in folders.keys.toList()..sort()) {
      final folder = folders[stamp]!;
      try {
        left.add(DeckWork._(folder, this));
      } on FileSystemException {
        continue;
      }
    }
    return left;
  }

  T _exclusive<T>(T Function() body) {
    folder.createSync(recursive: true);
    return File(p.join(folder.path, ".$talk.lock")).alone(body);
  }

  /// Moves the files [work] made to [results]. What a run before it made goes;
  /// what another run placed there since stays, and so does every file no run
  /// placed.
  DeckReport _place(DeckWork work) => _exclusive(() {
    final report = DeckReport.read(work.folder, placed: results)
      ..write(work.folder);
    results.createSync(recursive: true);
    final placed = <String, int>{
      if (_index.existsSync())
        ...(jsonDecode(_index.readAsStringSync()) as Map).cast<String, int>(),
    };
    for (final name in placed.keys.toList()) {
      if (placed[name]! >= work._started) continue;
      placed.remove(name);
      _remove(name);
    }
    final now = DateTime.now().microsecondsSinceEpoch;
    for (final file
        in work.folder.listSync(recursive: true).whereType<File>()) {
      final names = p.split(p.relative(file.path, from: work.folder.path));
      if (DeckWork._own.contains(names.first)) continue;
      final target = File(p.joinAll([results.path, ...names]));
      target.parent.createSync(recursive: true);
      file.renameSync(target.path);
      placed[p.posix.joinAll(names)] = now;
    }
    _index.writeAsStringSync(jsonEncode(placed));
    if (log.existsSync()) log.deleteSync();
    return report;
  });

  /// Removes the result [name] and the folders below [results] it leaves
  /// empty.
  void _remove(String name) {
    final file = File(p.joinAll([results.path, ...p.posix.split(name)]));
    if (file.existsSync()) file.deleteSync();
    var folder = file.parent;
    while (p.isWithin(results.path, folder.path) &&
        folder.existsSync() &&
        folder.listSync().isEmpty) {
      folder.deleteSync();
      folder = folder.parent;
    }
  }
}

/// The folder one run works in.
///
/// It holds a lock on a file in the folder while it lives, which the system
/// lets go of however the process ends, so a next run knows which folders
/// were left behind.
class DeckWork {
  DeckWork._(this.folder, DeckOutput output)
    : _output = output,
      _started = DateTime.now().microsecondsSinceEpoch,
      _alive = File(
        p.join(folder.path, _aliveFile),
      ).openSync(mode: FileMode.append) {
    try {
      _alive!.lockSync();
    } on FileSystemException {
      _alive!.closeSync();
      rethrow;
    }
  }

  /// A run in [folder] that belongs to whoever asked for it, such as an
  /// export of the studio, which reads the results there.
  DeckWork.kept(this.folder) : _output = null, _started = 0, _alive = null {
    folder.createSync(recursive: true);
  }

  /// The folder.
  final Directory folder;

  final DeckOutput? _output;
  final int _started;
  RandomAccessFile? _alive;

  static const _aliveFile = "alive.lock";

  /// What is not a result.
  static const _own = {
    ...{_aliveFile, _requestFile, _madeOfFile, FilmProgress.file},
    FilmProgress.shared,
  };
  static const _requestFile = "request.json";
  static const _madeOfFile = "made_of.txt";

  /// The file the run's request is in.
  File get request => File(p.join(folder.path, _requestFile));

  File get _madeOf => File(p.join(folder.path, _madeOfFile));

  Directory get _shared => Directory(p.join(folder.path, FilmProgress.shared));

  /// How many stretches of a film are done.
  int get stretches => _stretches.length;

  List<String> get _stretches => !_shared.existsSync()
      ? const []
      : [
          for (final file in _shared.listSync().whereType<File>())
            if (_stretch.firstMatch(p.basename(file.path)) case final match?)
              match[1]!,
        ];

  static final _stretch = RegExp(r"^(stretch_\d+)\.done$");

  /// Writes down that this run is [madeOf] this, so a film that is stopped can
  /// go on.
  void note({required String madeOf}) => _madeOf.writeAsStringSync(madeOf);

  bool _answers(String question, {required String madeOf}) {
    if (stretches == 0 || !request.existsSync() || !_madeOf.existsSync()) {
      return false;
    }
    if (_madeOf.readAsStringSync() != madeOf) return false;
    try {
      final asked = DeckRequest.fromJson(
        jsonDecode(request.readAsStringSync()) as Map<String, Object?>,
      );
      return jsonEncode(asked.questionIn(folder.path)) == question;
    } on FormatException {
      return false;
    }
  }

  void _keepStretches() {
    final done = _stretches.toSet();
    for (final file in _shared.listSync().whereType<File>()) {
      final name = p.basename(file.path);
      if (done.contains(name.split(".").first) && !name.endsWith(".list")) {
        continue;
      }
      file.deleteSync();
    }
  }

  /// Whether a person waits for the run, and not the studio, which shows how far
  /// it is itself.
  bool get isSeen => _output != null;

  /// Where the run makes a file that is asked for at [path]: in [folder] when
  /// that is among the results, so it is placed there with the others.
  String placeFor(String path) {
    final results = _output?.results.path;
    if (results == null || !p.isWithin(results, path)) return path;
    return p.join(folder.path, p.relative(path, from: results));
  }

  /// Puts the results where a person finds them and returns the report.
  DeckReport finish() {
    final output = _output;
    if (output == null) return DeckReport.read(folder);
    final report = output._place(this);
    remove();
    return report;
  }

  /// Ends a run that failed: keeps the stretches of a film that are done to go
  /// on from, and removes everything else.
  void abandon() {
    if (_output == null) return;
    if (stretches == 0 || !_madeOf.existsSync()) return remove();
    _release();
  }

  /// Removes the folder.
  void remove() {
    _release();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }

  void _release() {
    _alive?.closeSync();
    _alive = null;
  }
}
