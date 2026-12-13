import "dart:ffi";
import "dart:io";

import "package:ffi/ffi.dart";
import "package:meta/meta.dart";

/// Which file a path names, and how it last changed: its inode, change and
/// modification times and size. Two identities differ when the file was
/// written or replaced by another one, such as by a git branch switch,
/// which an open SQLite connection does not see: it keeps reading the old
/// file through its handle.
@immutable
class FileIdentity {
  const FileIdentity._(this.inode, this.changed, this.modified, this.size);

  /// The identity of the file at [path], or null when there is none.
  static FileIdentity? of(String path) {
    final stat = FileStat.statSync(path);
    if (stat.type == FileSystemEntityType.notFound) return null;
    return FileIdentity._(_inode(path), stat.changed, stat.modified, stat.size);
  }

  /// The file's inode number, or null where it cannot be read.
  final int? inode;

  /// When the file's inode last changed.
  final DateTime changed;

  /// When the file's bytes last changed.
  final DateTime modified;

  /// How many bytes the file holds.
  final int size;

  @override
  bool operator ==(Object other) =>
      other is FileIdentity &&
      other.inode == inode &&
      other.changed == changed &&
      other.modified == modified &&
      other.size == size;

  @override
  int get hashCode => Object.hash(inode, changed, modified, size);

  @override
  String toString() =>
      "FileIdentity(inode: $inode, changed: $changed, modified: $modified, "
      "size: $size)";
}

/// libc's `stat`, on the systems whose `struct stat` keeps the inode as 64
/// bits at byte 8 (macOS, and Linux on x64 and arm64); null elsewhere.
final int Function(Pointer<Utf8>, Pointer<Uint8>)? _stat = () {
  final String symbol;
  if (Platform.isMacOS) {
    symbol = Abi.current() == Abi.macosX64 ? r"stat$INODE64" : "stat";
  } else if (Abi.current() == Abi.linuxX64 || Abi.current() == Abi.linuxArm64) {
    symbol = "stat";
  } else {
    return null;
  }
  try {
    return DynamicLibrary.process().lookupFunction<
      Int32 Function(Pointer<Utf8>, Pointer<Uint8>),
      int Function(Pointer<Utf8>, Pointer<Uint8>)
    >(symbol);
  } on ArgumentError {
    return null;
  }
}();

int? _inode(String path) {
  final stat = _stat;
  if (stat == null) return null;
  return using((arena) {
    final buffer = arena<Uint8>(512);
    if (stat(path.toNativeUtf8(allocator: arena), buffer) != 0) return null;
    return (buffer + 8).cast<Uint64>().value;
  });
}
