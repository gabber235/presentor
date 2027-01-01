import "dart:io";

/// Work that only one program at a time may do.
extension AloneWithFile on File {
  /// Runs [body] while no other program is in here with this file, which is
  /// made when it is not there. It waits for one that is, until that is done or
  /// ends in any other way.
  ///
  /// It keeps programs apart, not two calls within one: on Linux a call for the
  /// same file inside [body] lets go of the lock of the outer one. [body] has to
  /// do its work before it returns, since an `async` one loses the lock at its
  /// first `await`.
  T alone<T>(T Function() body) {
    final lock = openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.blockingExclusive);
      return body();
    } finally {
      lock.closeSync();
    }
  }
}

/// Tells a lock that another process has from one that cannot be had at all.
extension HeldLock on FileSystemException {
  /// Whether another process holds the lock that was asked for. Anything else,
  /// such as a disk that knows no locks, says nothing of that process.
  bool get isHeld => _heldCodes.contains(osError?.errorCode);

  /// EAGAIN and EACCES of Linux and macOS, and ERROR_LOCK_VIOLATION of Windows.
  static final _heldCodes = Platform.isWindows
      ? const {33}
      : {if (Platform.isMacOS) 35 else 11, 13};
}
