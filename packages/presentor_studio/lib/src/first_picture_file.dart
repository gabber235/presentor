import "dart:convert";
import "dart:io";

import "package:crypto/crypto.dart";
import "package:path/path.dart" as p;
import "package:presentor_studio/src/take_snapshot.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The file where a talk keeps the picture it opens with until its 3D is ready.
/// It is made by the app and may be deleted at any time.
class FirstPictureFile {
  /// The file of [talk] in the talks folder at [root].
  FirstPictureFile.of(String root, String talk)
    : file = File(p.join(root, "build", "first_pictures", "$talk.picture"));

  /// Where it is.
  final File file;

  /// What stands for the app that is built now from [talk] in the talks folder
  /// at [root] with [defines], or null where pub has not resolved the talk.
  ///
  /// It follows from the content of every file the talk is built from and of
  /// those the defines name, which are found from [folder].
  static String? stampOf(
    String root,
    String talk, {
    List<String> defines = const [],
    String? folder,
  }) {
    final sources = _sourcesOf(root, talk);
    if (sources == null) return null;
    final said = [
      for (final define in defines) ...[
        define,
        for (final name in [define, define.split("=").skip(1).join("=")])
          if (name.isNotEmpty)
            if (File(p.join(folder ?? root, name)) case final file
                when file.existsSync())
              "${sha256.convert(file.readAsBytesSync())}",
      ],
    ];
    return "$sources ${sha256.convert(utf8.encode(jsonEncode(said)))}";
  }

  /// Whether the files of [talk] in the talks folder at [root] are still those
  /// of the app that [stamp] stands for.
  static bool isBuiltFromNow(String stamp, String root, String talk) =>
      _sourcesOf(root, talk) == stamp.split(" ").first;

  static String? _sourcesOf(String root, String talk) {
    try {
      return sourceStamp(root, talk: talk);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// What it holds, or null for nothing that can be read.
  KeptPicture? read() {
    try {
      return KeptPicture.fromBytes(file.readAsBytesSync());
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// Keeps [picture] in place of what it held.
  void write(KeptPicture picture) => file.replaceWithBytes(picture.toBytes());
}
