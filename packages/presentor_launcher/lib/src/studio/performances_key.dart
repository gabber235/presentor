import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

/// The name the performances of a talks folder are kept under on this
/// computer. It is written into the talks folder with the first performance,
/// so the folder still finds them once it is moved or renamed, and so does
/// another clone of it.
class PerformancesKey {
  /// The key of the talks folder at [workspace].
  PerformancesKey(this.workspace);

  /// The talks folder.
  final String workspace;

  /// Where a talks folder says its key.
  static const file = ".presentor/performances_key";

  static final _name = RegExp(r"^[\w!~*'()%-][\w.!~*'()%-]{0,199}$");

  File get _file => File(p.join(workspace, file));

  /// The name, made of the folder's name and its path until it is written.
  late final String value = _written ?? _made;

  String? get _written {
    try {
      final text = _file.readAsStringSync().trim();
      return _name.hasMatch(text) ? text : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  String get _made {
    final path = p.canonicalize(workspace);
    final name = Uri.encodeComponent(p.basename(path));
    return "$name-${_fingerprint(path)}";
  }

  /// A short name for [text] that stays the same, to tell folders with equal
  /// names apart.
  static String _fingerprint(String text) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(text)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, "0");
  }

  /// Writes the key into the talks folder, unless it is there. A folder that
  /// cannot be written to keeps the key made of its path.
  void keep() {
    if (_written != null) return;
    try {
      _file.parent.createSync(recursive: true);
      _file.writeAsStringSync("$value\n", flush: true);
    } on FileSystemException {
      return;
    }
  }
}
