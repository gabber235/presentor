import "dart:io";

import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// Waiting for another writer on a connection to a studio file.
extension WriterWait on Database {
  /// Lets this connection wait up to [wait] for the lock of another writer
  /// before it fails, by the clock.
  ///
  /// SQLite's own `busy_timeout` adds up the sleeps it asked for, and the
  /// profiler of a Flutter debug or profile run wakes it from each one, so
  /// there its five seconds are over within a tenth of one.
  void waitForWriters(Duration wait) {
    final waited = Stopwatch();
    busyHandler = (count) {
      if (count == 0) {
        waited
          ..reset()
          ..start();
      }
      if (waited.elapsed >= wait) return false;
      sleep(count < 10 ? 1.ms : 10.ms);
      return true;
    };
  }
}
