import "dart:convert";
import "dart:typed_data";

import "package:presentor_timing/src/launcher_names.dart";

/// The picture a talk opens with while its 3D gets ready, as it is kept in one
/// file: what it shows and the picture itself can never belong to two different
/// moments.
class KeptPicture {
  /// A [png] of [look], made by the app that [stamp] stands for.
  const KeptPicture({
    required this.stamp,
    required this.look,
    required this.png,
  });

  /// The picture that [toBytes] gave as [bytes].
  ///
  /// Throws a [FormatException] for anything else.
  factory KeptPicture.fromBytes(Uint8List bytes) {
    final end = bytes.indexOf(_lineEnd);
    if (end < 0) throw const FormatException("No kept picture");
    final said = jsonDecode(utf8.decode(Uint8List.sublistView(bytes, 0, end)));
    if (said case {"stamp": final String stamp, "look": final String look}) {
      return KeptPicture(
        stamp: stamp,
        look: look,
        png: Uint8List.sublistView(bytes, end + 1),
      );
    }
    throw FormatException("No kept picture", said);
  }

  /// Where the app of a build carries the picture that the talk with the id
  /// [talk] opens with among its assets.
  static String assetOf(String talk) => "${AppAssets.pictures}/$talk.picture";

  static const _lineEnd = 10;

  /// What stands for the code, the assets and the defines of the app.
  final String stamp;

  /// Everything else that decides what it shows, as text.
  final String look;

  /// The picture, as a PNG file.
  final Uint8List png;

  /// This as a file: a line of JSON with the [png] after it.
  Uint8List toBytes() =>
      (BytesBuilder(copy: false)
            ..add(utf8.encode(jsonEncode({"stamp": stamp, "look": look})))
            ..addByte(_lineEnd)
            ..add(png))
          .takeBytes();
}
