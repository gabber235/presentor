/// Which pictures a talk has of the first moment of what takes long to get
/// ready, by what they show, and the code and assets they were made from.
class FirstPictureIndex {
  /// An index of [files] made from the sources [stamp] stands for.
  const FirstPictureIndex({required this.stamp, this.files = const {}});

  /// The index that [toJson] gave as [json].
  ///
  /// Throws a [FormatException] for anything else.
  factory FirstPictureIndex.fromJson(Object? json) {
    if (json case {"stamp": final String stamp, "files": final Map files}) {
      return FirstPictureIndex(
        stamp: stamp,
        files: {
          for (final MapEntry(:key, :value) in files.entries) "$key": "$value",
        },
      );
    }
    throw FormatException("No index of first pictures", json);
  }

  /// The name of its file, beside the pictures.
  static const file = "pictures.json";

  /// What stands for the sources.
  final String stamp;

  /// The name of the file of each picture, by what it shows.
  final Map<String, String> files;

  /// This as JSON.
  Map<String, Object?> toJson() => {"stamp": stamp, "files": files};
}
