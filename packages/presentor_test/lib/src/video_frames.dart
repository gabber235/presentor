import "dart:io";
import "dart:typed_data";

import "package:flutter/widgets.dart";

/// Samples bundled movies in a film worker without a live player or temporary
/// pictures. Each clip retains only its most recent requested frame.
class VideoFrames {
  final _last = <String, (Duration, MemoryImage)>{};

  /// Reads the frame at [position], holding the last frame at the end.
  MemoryImage frame(String asset, Duration position) {
    final cached = _last[asset];
    if (cached != null && cached.$1 == position) return cached.$2;
    final root = Directory("build/unit_test_assets").resolveSymbolicLinksSync();
    if (asset.contains(r"\") ||
        asset
            .split("/")
            .any((part) => part.isEmpty || part == ".." || part == ".")) {
      throw const FormatException("Invalid video asset key");
    }
    final source = File("$root/$asset").resolveSymbolicLinksSync();
    if (!source.startsWith("$root${Platform.pathSeparator}")) {
      throw const FormatException("Video must be a bundled asset");
    }
    final time = position.isNegative ? Duration.zero : position;
    Uint8List decode({required bool last}) {
      final result = Process.runSync("ffmpeg", [
        "-v",
        "error",
        "-nostdin",
        if (last) ...[
          "-sseof",
          "-0.5",
        ] else ...[
          "-ss",
          "${time.inMicroseconds}us",
        ],
        "-i",
        source,
        "-an",
        if (last) ...["-vf", "reverse"],
        "-frames:v",
        "1",
        "-f",
        "image2pipe",
        "-vcodec",
        "png",
        "pipe:1",
      ], stdoutEncoding: null);
      if (result.exitCode != 0) throw StateError("Cannot decode a video asset");
      return result.stdout as Uint8List;
    }

    var bytes = decode(last: false);
    if (bytes.isEmpty) bytes = decode(last: true);
    if (bytes.isEmpty) throw StateError("The video has no pictures");
    final image = MemoryImage(bytes);
    _last[asset] = (position, image);
    return image;
  }
}
