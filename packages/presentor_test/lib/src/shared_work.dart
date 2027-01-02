import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// One run of the deck tool shared by several testers, each a process of its
/// own: they split its items, such as slides or stretches of a film, through
/// the files of one [folder].
///
/// Every worker goes through the items in the same order and does the ones
/// it can [claim], so a fast worker does more of them and none waits for
/// another. The first worker, which [leads], then puts the results together.
///
/// A worker holds a lock on a file of its own while it lives, which the
/// system lets go of however it ends, so [result] throws for an item whose
/// worker died and never waits for it forever.
class SharedWork {
  /// Joins the run in [folder], which exists, as [worker], counted from 0.
  SharedWork(this.folder, this.worker)
    : _alive = File(
        "${folder.path}/$worker.worker",
      ).openSync(mode: FileMode.write) {
    _alive.lockSync();
  }

  /// Where the workers keep what they claimed and made.
  final Directory folder;

  /// The number of this worker.
  final int worker;

  final RandomAccessFile _alive;

  /// Whether this worker puts the results of all of them together.
  bool get leads => worker == 0;

  File _file(String name) => File("${folder.path}/$name");

  /// Runs [body] while no other worker is in here. Every file the workers
  /// share is read and written so: some systems do not let a file be replaced
  /// while another worker reads it.
  T _exclusive<T>(T Function() body) => _file("dispatch.lock").alone(body);

  /// Stops work as soon as another worker has reported an error.
  void check() => _exclusive(_check);

  void _check() {
    if (_failure case final failure?) throw StateError(failure);
  }

  /// Publishes an owner atomically. An interrupted writer leaves only a
  /// private temporary file, so a later worker can still claim the item.
  bool claim(String item) => _exclusive(() {
    _check();
    if (_file("$item.claim").existsSync()) return false;
    _place("$item.claim", "$worker");
    return true;
  });

  /// Whether every one of [items] is claimed, so nothing is left to do.
  bool allClaimed(Iterable<String> items) =>
      items.every((item) => _file("$item.claim").existsSync());

  /// Gives [item], which this worker claimed, its [result].
  void finish(String item, String result) =>
      _exclusive(() => _place("$item.done", result));

  /// Tells the other workers that this one failed with [error], so they stop.
  /// The first failure is the one that counts.
  void fail(Object error) => _exclusive(() {
    if (_failure == null) _place("failed", "Worker $worker failed: $error");
  });

  /// Leaves [sign] the first time the run reaches it, so the command line can
  /// tell when that was.
  void reach(String sign) {
    final file = _file(sign);
    if (!file.existsSync()) file.createSync();
  }

  /// The result of [item], or `null` while its worker is still at it.
  ///
  /// Throws a [StateError] when a worker failed, or when the one that
  /// claimed the item is gone.
  String? result(String item) => _exclusive(() {
    _check();
    final done = _file("$item.done");
    if (done.existsSync()) return done.readAsStringSync();
    final claim = _file("$item.claim");
    if (!claim.existsSync()) return null;
    final owner = int.tryParse(claim.readAsStringSync());
    if (owner == null) throw StateError("Invalid owner for $item");
    if (owner == worker || _lives(owner)) return null;
    if (done.existsSync()) return done.readAsStringSync();
    throw StateError("Worker $owner stopped before it finished $item");
  });

  /// Notes how much of the run this worker did, for [progress].
  void note(int amount) =>
      _exclusive(() => _place("$worker.progress", "$amount"));

  /// The sum of what every worker noted.
  int get progress => _exclusive(
    () => folder
        .listSync()
        .whereType<File>()
        .where((file) => _isNote.hasMatch(p.basename(file.path)))
        .fold(0, (sum, file) => sum + int.parse(file.readAsStringSync())),
  );

  /// A note in its place. One that is still being written, or that a worker
  /// left when it died, has a name of its own with the same ending.
  static final _isNote = RegExp(r"^\d+\.progress$");

  /// Says what this worker does now, such as `drawing 7/3`, and how much the
  /// whole run has to do ([note]), for whoever waits for it.
  void tell(String doing, {required int total}) => _exclusive(
    () => _place(
      CheckProgress.file,
      jsonEncode(CheckProgress(doing, total: total).toJson()),
    ),
  );

  /// Leaves the run.
  void close() => _alive.closeSync();

  String? get _failure {
    final failed = _file("failed");
    return failed.existsSync() ? failed.readAsStringSync() : null;
  }

  bool _lives(int other) {
    final file = _file("$other.worker").openSync(mode: FileMode.append);
    try {
      file.lockSync();
      return false;
    } on FileSystemException catch (error) {
      if (!error.isHeld) rethrow;
      return true;
    } finally {
      file.closeSync();
    }
  }

  /// Writes a file no other worker reads half of. It means nothing after the
  /// run, so nobody waits until the disk has it.
  void _place(String name, String text) =>
      _file(name).replaceWith((part) => part.writeAsStringSync(text));
}
