import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The studio file of [talk], in its folder.
String studioFileOf(Talk talk) => p.join(talk.package.path, StudioStore.file);

/// The timings in the studio file of [talk], or none when it has none or
/// no whole one yet. Never writes the file.
StudioTimes readStudio(Talk talk) {
  final store = StudioStore.open(studioFileOf(talk));
  try {
    return store.times;
  } finally {
    store.close();
  }
}
