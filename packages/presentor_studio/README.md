# presentor_studio

The studio data of a [Presentor](https://github.com/gabber235/presentor) talk: `talks/<talk>/studio.db`, a plain SQLite file committed to git with one table of settings, `(key, setting) -> value`, such as the `hold` of a stage, the `length` of a beat, the `wait` before it and the `at` of a mark. Its `conflicts` table holds what a git merge could not merge, until a write of that cell resolves it.

`StudioStore` reads and writes the file, as the cells of an `Overrides` (from `presentor_timing`). `StudioStore.create` makes a talk's first file; `StudioStore.open` only follows one, and never makes or changes it, so a file git is checking out is left alone until it is whole; `StudioStore.read` reads one once. A file the store cannot read (of a newer or older Presentor, or damaged) is a `StudioFileException` whose message names the command that fixes it.

One writer at a time locks the file. A busy file can report `StudioFileProblem.locked`. Wait for the other writer and read the file again before changing it.

A damaged file can be recovered in [Studio](https://github.com/gabber235/presentor/blob/main/doc/studio.md#save-and-recover). Keep the last good copy in Git.

The store needs SQLite through `dart:ffi`, so it runs on desktop and in the command line. What can be set and `Overrides` are pure Dart in `presentor_timing`, which runs everywhere, also on the web, where a build carries the settings in place of the file.
