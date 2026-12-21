import "package:presentor_launcher/src/studio/media_index.dart";

/// Reads the shared annotations for one content hash.
Future<MediaLabels> readLabels(String root, String hash) async =>
    const MediaLabels();

/// Saves annotations separately from automatic cue groups.
Future<void> writeLabels(String root, String hash, MediaLabels labels) async =>
    throw UnsupportedError("Desktop only");

/// Reads or computes the acoustic profile off the UI thread.
Future<MediaProfile> indexAudio(String root, String hash, String path) async =>
    const MediaProfile([], []);
