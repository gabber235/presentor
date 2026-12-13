import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The studio file of [talk], in its folder.
String studioFileOf(Talk talk) => p.join(talk.package.path, StudioStore.file);

/// The timings in the studio file of [talk], or none when it has none.
StudioTimes readStudio(Talk talk) {
  final path = studioFileOf(talk);
  if (!File(path).existsSync()) return StudioTimes.none;
  final store = StudioStore.open(path);
  try {
    return store.times;
  } finally {
    store.close();
  }
}
