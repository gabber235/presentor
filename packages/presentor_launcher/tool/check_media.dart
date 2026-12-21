import "dart:io";
import "dart:typed_data";
import "package:presentor_launcher/src/studio/media_index.dart";

void main() {
  final files =
      Directory("../presentor_cli/starter_sounds")
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith(".wav"))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final profiles = <String, MediaProfile>{};
  final samples = <Int16List>[];
  var tags = 0;
  var falseSplits = 0;
  for (final f in files) {
    final pcm =
        Process.runSync("ffmpeg", [
              "-v",
              "error",
              "-i",
              f.path,
              "-ac",
              "1",
              "-ar",
              "16000",
              "-f",
              "s16le",
              "-",
            ], stdoutEncoding: null).stdout
            as Uint8List;
    final x = Int16List.sublistView(pcm);
    samples.add(x);
    final profile = profiles[f.path] = MediaProfile.measure(x);
    if (profile.ranges.isNotEmpty) falseSplits++;
    if (mediaWords(
      f.uri.pathSegments.last,
    ).contains(f.parent.uri.pathSegments.reversed.elementAt(1))) {
      tags++;
    }
  }
  for (final n in [1, 3]) {
    final hits = profiles.entries.where(
      (e) => e.value
          .nearest(profiles)
          .take(n)
          .any((k) => File(k).parent.path == File(e.key).parent.path),
    );
    stdout.writeln("Same group in first $n: ${hits.length}/${files.length}");
  }
  stdout.writeln("Filename matches: $tags. Single sounds split: $falseSplits.");
  for (final gap in [50, 150, 300]) {
    var found = 0;
    for (var i = 0; i < samples.length; i++) {
      final mix = Int16List.fromList([
        for (var j = 0; j < 3; j++) ...[
          ...samples[(i + j) % samples.length],
          ...List.filled(gap * 16, 0),
        ],
      ]);
      if (MediaProfile.measure(mix).ranges.length == 3) found++;
    }
    stdout.writeln("Three regions at ${gap}ms gaps: $found/${files.length}");
  }
}
