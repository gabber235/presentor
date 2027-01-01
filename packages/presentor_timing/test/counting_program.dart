import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// A program of its own for `file_lock_test.dart` that adds one to `count` in
/// the folder of the first argument, as many times as the second says, each
/// time alone with `lock`. It says "collided" when another is in there too.
/// With "stays" as third argument it then goes in once more, says "holding" and
/// stays there until it is stopped. With "asks" it first asks for the lock
/// without waiting, and says "refused" when another program has it.
Future<void> main(List<String> arguments) async {
  final [folder, times, ...rest] = arguments;
  final lock = File(p.join(folder, "lock"));
  final count = File(p.join(folder, "count"));
  final inside = File(p.join(folder, "inside"));
  if (rest.contains("asks")) {
    stdout.writeln(_isRefused(lock) ? "refused" : "let in");
    await stdout.flush();
  }
  for (var i = 0; i < int.parse(times); i++) {
    lock.alone(() {
      try {
        inside.createSync(exclusive: true);
      } on FileSystemException {
        stdout.writeln("collided");
      }
      final before = int.parse(count.readAsStringSync());
      sleep(1.ms);
      count.writeAsStringSync("${before + 1}");
      inside.deleteSync();
    });
  }
  if (!rest.contains("stays")) return;
  final held = lock.openSync(mode: FileMode.append)
    ..lockSync(FileLock.blockingExclusive);
  stdout.writeln("holding");
  await stdout.flush();
  await Future<void>.delayed(10.minutes);
  held.closeSync();
}

bool _isRefused(File lock) {
  final asked = lock.openSync(mode: FileMode.append);
  try {
    asked.lockSync();
    return false;
  } on FileSystemException catch (error) {
    if (!error.isHeld) rethrow;
    return true;
  } finally {
    asked.closeSync();
  }
}
