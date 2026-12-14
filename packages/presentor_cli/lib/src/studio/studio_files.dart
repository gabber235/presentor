import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The studio file of [talk], in its folder.
String studioFileOf(Talk talk) => p.join(talk.package.path, StudioStore.file);

/// What [read] gives of the studio file of [talk], read once without
/// writing it; [read] sees no settings and no conflicts when the talk has
/// no file, or no whole one yet.
T readStudio<T>(Talk talk, T Function(StudioStore store) read) {
  final store = StudioStore.open(studioFileOf(talk));
  try {
    return read(store);
  } finally {
    store.close();
  }
}

/// How many conflicts a git merge left in the studio file of [talk].
///
/// Throws a [StateError] when the file cannot be read, such as one of a
/// newer schema.
int studioConflictsOf(Talk talk) =>
    readStudio(talk, (store) => store.conflicts.length);
