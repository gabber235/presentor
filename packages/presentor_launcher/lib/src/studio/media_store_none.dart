import "package:presentor_launcher/src/studio/media_index.dart";

/// Reads the shared annotations for one content hash.
Future<MediaLabels> readLabels(String root, String hash) async =>
    const MediaLabels();

/// Changes the annotations for one content hash as they are on disk now, so
/// what another Studio saved in the meantime is kept, and gives the result.
Future<MediaLabels> changeLabels(
  String root,
  String hash,
  MediaLabels Function(MediaLabels kept) change,
) async => throw UnsupportedError("Desktop only");

/// Reads or computes the acoustic profile off the UI thread.
Future<MediaProfile> indexAudio(String root, String hash, String path) async =>
    const MediaProfile([], []);
