import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/src/take_snapshot.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The folder where a talk keeps the pictures of the first moment of its 3D.
/// It is made by the app and may be deleted at any time.
///
/// A picture only counts for the sources it was made from ([stampOf]): with
/// another stamp the folder starts afresh.
class FirstPictureFolder {
  /// The folder at [path].
  const FirstPictureFolder(this.path);

  /// The folder of [talk] in the talks folder at [root].
  FirstPictureFolder.of(String root, String talk)
    : path = p.join(root, "build", "first_pictures", talk);

  /// Where it is.
  final String path;

  /// How many pictures it keeps at most: those of a long talk in light and
  /// dark.
  static const most = 48;

  /// What stands for the code and assets [talk] of the talks folder at [root]
  /// runs with now, or null where pub has not resolved it. It changes when a
  /// file is added, removed or written again.
  static String? stampOf(String root, String talk) {
    try {
      return sourceStamp(root, talk: talk);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  FirstPictureIndex? get _index {
    try {
      final file = File(p.join(path, FirstPictureIndex.file));
      if (!file.existsSync()) return null;
      return FirstPictureIndex.fromJson(jsonDecode(file.readAsStringSync()));
    } on FormatException {
      return null;
    }
  }

  /// What stands for the sources that what it holds was made from, or null when
  /// it holds nothing.
  String? get stamp => _index?.stamp;

  /// The name of the file in it of each picture made from the sources [stamp]
  /// stands for, by its look.
  Map<String, String> filesFor(String stamp) => switch (_index) {
    final index? when index.stamp == stamp => index.files,
    _ => const {},
  };

  /// The picture of [look] made from the sources [stamp] stands for, as a PNG
  /// file, or null.
  File? find(String look, {required String stamp}) {
    final name = filesFor(stamp)[look];
    if (name == null) return null;
    final file = File(p.join(path, name));
    return file.existsSync() ? file : null;
  }

  /// Keeps the PNG file [bytes] as the picture of [look], made from the sources
  /// [stamp] stands for, and lets go of what was made from others.
  void keep(String look, List<int> bytes, {required String stamp}) {
    final files = {...filesFor(stamp)}..remove(look);
    while (files.length >= most) {
      files.remove(files.keys.first);
    }
    final name = "${DateTime.now().microsecondsSinceEpoch}.png";
    files[look] = name;
    File(p.join(path, name)).replaceWithBytes(bytes);
    File(p.join(path, FirstPictureIndex.file)).replaceWithString(
      jsonEncode(FirstPictureIndex(stamp: stamp, files: files)),
    );
    for (final file in Directory(path).listSync().whereType<File>()) {
      final other = p.basename(file.path);
      if (p.extension(other) != ".png" || other.startsWith(".")) continue;
      if (!files.containsValue(other)) file.deleteSync();
    }
  }
}
