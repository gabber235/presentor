# presentor_studio

The studio data of a [Presentor](https://github.com/gabber235/presentor) talk: `talks/<talk>/studio.db`, a plain SQLite file committed to git with one table of settings, `(key, setting) -> value`, such as the `hold` of a stage, the `length` of a beat, the `wait` before it and the `at` of a mark. The `conflicts` table stores the versions for each choice. Editing a value in Studio leaves the choice open. Choosing a version saves the value and clears the choice together. Later merges keep open choices. If one branch chose and the other left the same choice open, the decision stands.

`StudioStore` reads and writes the file, as the cells of an `Overrides` (from `presentor_timing`). `StudioStore.create` makes a talk's first file; `StudioStore.open` only follows one, and never makes or changes it, so a file git is checking out is left alone until it is whole; `StudioStore.read` reads one once. A file the store cannot read (of a newer or older Presentor, or damaged) is a `StudioFileException` whose message names the command that fixes it.

Every connection keeps its rollback journal in memory, since a journal file next to the database would outlive a checkout and be played into the new file. The cost: a process killed in the middle of a save can damage the file, and the last committed copy in git is the one to restore (`git checkout -- <file>`).

The store needs SQLite through `dart:ffi`, so it runs on desktop and in the command line. What can be set and `Overrides` are pure Dart in `presentor_timing`, which runs everywhere, also on the web, where a build carries the settings in place of the file.
