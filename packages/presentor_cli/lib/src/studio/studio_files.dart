import "package:path/path.dart" as p;
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The studio file of a talk, read through the store.
extension TalkStudio on Talk {
  /// The path of the talk's studio file, in its folder.
  String get studioFile => p.join(package.path, StudioStore.file);

  /// What [read] gives of the talk's studio file, read once without
  /// writing it ([StudioStore.read]); [read] sees no settings and no
  /// conflicts when the talk has no file.
  ///
  /// Throws a [StudioFileException] when the file cannot be read.
  T readStudio<T>(T Function(StudioStore store) read) =>
      StudioStore.read(studioFile, read);

  /// How many conflicts a git merge left in the talk's studio file.
  ///
  /// Throws a [StudioFileException] when the file cannot be read.
  int get studioConflicts => readStudio((store) => store.conflicts.length);

  /// Brings the talk's studio file to the schema this Presentor writes,
  /// when it has one ([StudioStore.create]): what a write does first, so
  /// that nothing reads an older file before it.
  ///
  /// Throws a [StudioFileException] when the file cannot be brought up to
  /// date, such as one of a newer schema or a damaged one.
  void upgradeStudio() {
    if (!StudioStore.exists(studioFile)) return;
    StudioStore.create(studioFile).close();
  }
}

/// The sound library of a talks folder, `sounds/library.db` at its root.
extension FolderLibrary on TalksFolder {
  /// The folder of the library, with its file, audio and credits.
  String get libraryFolder => p.join(root, SoundLibrary.folder);

  /// The path of the library's file.
  String get libraryFile => p.join(libraryFolder, SoundLibrary.file);

  /// What [read] gives of the library, read once without writing it; a
  /// folder without a library has no sounds.
  ///
  /// Throws a [StudioFileException] when the file cannot be read.
  T readLibrary<T>(T Function(StudioStore store) read) =>
      StudioStore.read(libraryFile, read, schema: StudioSchema.library);

  /// The folder's sound library, or an empty one where it has none.
  ///
  /// Throws a [StudioFileException] when the file cannot be read.
  SoundLibrary get library => StudioStore.exists(libraryFile)
      ? readLibrary((store) => store.library)
      : SoundLibrary.none;
}
