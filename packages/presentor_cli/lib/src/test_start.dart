import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/presentor_timing.dart";

/// The start of a `flutter test` in the folder of one package.
///
/// Flutter empties and fills folders in `build` of the package before it runs
/// the first test. Two runs that do so at the same moment take files from under
/// each other. So they start one after the other, and run side by side from
/// their first test on, which [sign] tells.
///
/// The system lets go of the start when the process that has it ends in any way.
/// It keeps processes apart, not two starts in one process.
class TestStart {
  /// A start in the folder [package].
  ///
  /// After [patience], ten minutes unless given, it goes on while another still
  /// has the start. [say] tells the presenter what it waits for.
  TestStart(
    String package, {
    Duration? patience,
    void Function(String line)? say,
  }) : patience = patience ?? 10.minutes,
       say = say ?? stderr.writeln,
       _folder = Directory(p.join(package, "build", "presentor_start"));

  /// What the code of a test imports for [sign].
  static const import = 'import "dart:io" as start;';

  /// How long another may have the start.
  final Duration patience;

  /// Tells the presenter one line.
  final void Function(String line) say;

  final Directory _folder;

  late final _sign = File(p.join(_folder.path, "started_$pid"));

  /// The Dart statement with which a test says that it runs. It goes first in
  /// the `main` of every test file of the run, next to [import].
  String get sign {
    final path = jsonEncode(_sign.path).replaceAll(r"$", r"\$");
    return "start.File($path).createSync();";
  }

  /// Runs [tests], a run of test files with [sign], once no other process starts
  /// in this package. The next one can start when the first of the files runs,
  /// or when [tests] ends before that.
  Future<T> run<T>(Future<T> Function() tests) async {
    _folder.createSync(recursive: true);
    final Future<T> result;
    final lock = File(
      p.join(_folder.path, "lock"),
    ).openSync(mode: FileMode.append);
    try {
      if (await _isMine(lock)) _forgetEarlier();
      _sign._forget();
      var isDone = false;
      result = tests().whenComplete(() => isDone = true)..ignore();
      while (!isDone && !_sign.existsSync()) {
        await Future<void>.delayed(50.ms);
      }
    } finally {
      lock.closeSync();
    }
    try {
      return await result;
    } finally {
      _sign._forget();
    }
  }

  /// Waits until this process has [lock]. False when it goes on without, since
  /// another has it for longer than [patience] or this disk knows no locks.
  Future<bool> _isMine(RandomAccessFile lock) async {
    final waited = Stopwatch()..start();
    var hasSaid = false;
    while (true) {
      try {
        lock.lockSync();
        return true;
      } on FileSystemException catch (error) {
        if (!error._isTaken) return false;
      }
      if (waited.elapsed > patience) {
        say("The other presentor command is still starting. Going on.");
        return false;
      }
      if (!hasSaid && waited.elapsed > 1.seconds) {
        hasSaid = true;
        say("Waiting for another presentor command that is starting.");
      }
      await Future<void>.delayed(50.ms);
    }
  }

  /// Removes the signs that runs which were stopped left behind. Whoever has the
  /// start can: every other run of which the sign stands here has used it.
  void _forgetEarlier() {
    for (final file in _folder.listSync().whereType<File>()) {
      if (p.basename(file.path).startsWith("started_")) file._forget();
    }
  }
}

extension on File {
  /// Removes it when it is there.
  void _forget() {
    try {
      deleteSync();
    } on PathNotFoundException {
      return;
    }
  }
}

extension on FileSystemException {
  /// Whether a lock failed because another process has it: `EAGAIN` on Linux and
  /// macOS, `EACCES`, and `ERROR_LOCK_VIOLATION` on Windows.
  bool get _isTaken => const {11, 35, 13, 33}.contains(osError?.errorCode);
}
