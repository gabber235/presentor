/// How large a file is, to read.
extension FileSize on int {
  /// This many bytes as a compact size, such as `4.2 MB`.
  String get asFileSize {
    if (this < 1024) return "$this B";
    final kb = this / 1024;
    if (kb < 1024) return "${kb.toStringAsFixed(1)} KB";
    final mb = kb / 1024;
    if (mb < 1024) return "${mb.toStringAsFixed(1)} MB";
    return "${(mb / 1024).toStringAsFixed(2)} GB";
  }
}
