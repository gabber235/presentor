import "dart:convert";
import "dart:io";
import "dart:isolate";
import "dart:typed_data";
import "package:presentor_launcher/src/studio/media_index.dart";
import "package:presentor_timing/host.dart";

/// Reads the shared annotations for one content hash.
Future<MediaLabels> readLabels(String root, String hash) async {
  final file = File("$root/media/$hash.json");
  if (!await file.exists()) return const MediaLabels();
  return MediaLabels.read(
    jsonDecode(await file.readAsString()) as Map<String, dynamic>,
  );
}

/// Saves annotations separately from automatic cue groups.
Future<void> writeLabels(String root, String hash, MediaLabels labels) async =>
    File("$root/media/$hash.json").replaceWithString(jsonEncode(labels));

/// Reads or computes the acoustic profile off the UI thread.
Future<MediaProfile> indexAudio(String root, String hash, String path) async {
  final cache = File("$root/build/media/v1/$hash.json");
  final cached = await _cached(cache);
  if (cached != null) return cached;
  final result = await _analyze(path);
  try {
    cache.replaceWithString(jsonEncode(result));
  } on FileSystemException {
    return result;
  }
  return result;
}

Future<MediaProfile?> _cached(File cache) async {
  try {
    final profile = MediaProfile.read(
      jsonDecode(await cache.readAsString()) as Map<String, dynamic>,
    );
    if (profile.features.length == 6 || profile.features.isEmpty) {
      return profile;
    }
  } on Object {
    return null;
  }
  return null;
}

Future<MediaProfile> _analyze(String path) => Isolate.run(() {
  final process = Process.runSync("ffmpeg", [
    "-nostdin",
    "-v",
    "error",
    "-protocol_whitelist",
    "file,pipe",
    if (path.toLowerCase().endsWith(".wav")) ...["-f", "wav"],
    "-i",
    path,
    "-map",
    "0:a:0",
    "-t",
    "60",
    "-ac",
    "1",
    "-ar",
    "16000",
    "-f",
    "s16le",
    "-",
  ], stdoutEncoding: null);
  if (process.exitCode != 0) {
    throw const FormatException("Audio could not be decoded");
  }
  final bytes = process.stdout as Uint8List;
  return MediaProfile.measure(Int16List.sublistView(bytes));
});
