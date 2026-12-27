import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Where the runs of one `presentor deck` command on one talk put what they
/// make.
///
/// Every run works in a folder of its own and moves what it made to
/// [results] once it is done, so runs side by side do not break each other
/// and a run that fails leaves the pictures of the last good one.
class DeckOutput {
  /// The output of [command] below [talk], the folder of a talk's runs.
  DeckOutput(this.talk, this.command);

  /// The folder of every command's output for the talk.
  final Directory talk;

  /// The name of the command, such as `shoot`.
  final String command;

  /// Where a person finds what the last run made.
  Directory get results => Directory(p.join(talk.path, command));

  /// The whole log of the last run that failed.
  File get log => File(p.join(talk.path, "$command.log"));

  File get _index => File(p.join(results.path, ".placed.json"));

  /// A new run, after removing what stopped runs left.
  DeckWork start() => _exclusive(() {
    for (final left in _left()) {
      left.remove();
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return DeckWork._(
      Directory(p.join(talk.path, ".$command-$pid-$stamp"))..createSync(),
      this,
    );
  });

  /// The latest stopped run whose folder [matches], with only the frames it
  /// drew, or `null` when there is none.
  DeckWork? resume(bool Function(Directory folder) matches) => _exclusive(() {
    final left = _left();
    final found = left.where((work) => matches(work.folder)).lastOrNull;
    for (final work in left) {
      if (work != found) work._release();
    }
    return found?.._keepFrames();
  });

  /// The runs that no process works on any more, oldest first.
  List<DeckWork> _left() {
    final folders = <int, Directory>{};
    for (final entity in talk.listSync().whereType<Directory>()) {
      final name = RegExp(
        "^\\.$command-([0-9]+)-([0-9]+)\$",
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
    talk.createSync(recursive: true);
    final lock = File(
      p.join(talk.path, ".$command.lock"),
    ).openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.blockingExclusive);
      return body();
    } finally {
      lock.closeSync();
    }
  }

  /// Moves the files [work] made to [results]. What a run before it made goes;
  /// what another run placed there since stays, and so does every file no run
  /// placed.
  DeckReport _place(DeckWork work) => _exclusive(() {
    final report = DeckReport.read(work.folder, placed: results)
      ..write(work.folder);
    _emptyOldLayout();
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

  /// Presentor 0.1 kept no index and emptied the folder on every run, which
  /// its request file tells.
  void _emptyOldLayout() {
    if (_index.existsSync()) return;
    if (!File(p.join(results.path, DeckWork._requestFile)).existsSync()) return;
    results.deleteSync(recursive: true);
  }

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
  static const _own = {_aliveFile, _requestFile, FilmProgress.file};
  static const _requestFile = "request.json";

  /// The file the run's request is in.
  File get request => File(p.join(folder.path, _requestFile));

  /// The folders with the frames of films, which take long to draw.
  List<Directory> get frames => [
    for (final entity in folder.listSync().whereType<Directory>())
      if (entity.path.endsWith(".frames")) entity,
  ];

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

  /// Ends a run that failed: keeps its [frames] to resume from and removes
  /// everything else.
  void abandon() {
    if (_output == null) return;
    if (frames.isEmpty) return remove();
    _release();
  }

  /// Removes the folder.
  void remove() {
    _release();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }

  void _keepFrames() {
    for (final entity in folder.listSync()) {
      if (p.basename(entity.path) == _aliveFile) continue;
      if (entity.path.endsWith(".frames")) continue;
      entity.deleteSync(recursive: true);
    }
  }

  void _release() {
    _alive?.closeSync();
    _alive = null;
  }
}
