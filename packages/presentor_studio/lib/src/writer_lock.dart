import "dart:io";

import "package:presentor_studio/src/writer_wait.dart";
import "package:sqlite3/sqlite3.dart";

/// The right to write some files, which one writer on this computer holds at
/// a time, whatever isolate or program it is in.
///
/// It is the lock SQLite takes on an empty file of its own, which stays where
/// it is. A program that dies lets go of it, so nothing is ever left locked.
class WriterLock {
  WriterLock._(this._file);

  /// Takes the lock of the file at [path], which is made when it is not
  /// there, or gives null while another writer holds it for longer than
  /// [wait]. Waiting stops this isolate.
  ///
  /// Throws a [FileSystemException] when the file cannot be opened, such as
  /// in a folder that is not there.
  static WriterLock? tryTake(String path, {Duration wait = Duration.zero}) {
    Database? file;
    try {
      file = sqlite3.open(path)
        ..waitForWriters(wait)
        ..execute("BEGIN EXCLUSIVE");
      return WriterLock._(file);
    } on SqliteException catch (error) {
      file?.close();
      if (error.resultCode == _busy) return null;
      throw FileSystemException(error.message, path);
    }
  }

  /// SQLITE_BUSY: another writer holds the lock.
  static const _busy = 5;

  Database? _file;

  /// Lets go of the lock. Safe to call more than once.
  void release() {
    _file?.close();
    _file = null;
  }
}
