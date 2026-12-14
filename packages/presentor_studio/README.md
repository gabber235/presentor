# presentor_studio

The studio data of a [Presentor](https://github.com/gabber235/presentor) talk: `talks/<talk>/studio.db`, a plain SQLite file committed to git with one table of settings, `(key, setting) -> value`, such as the `hold` of a stage, the `length` of a beat and the `at` of a mark. Its `conflicts` table holds what a git merge could not merge, until a write of that cell resolves it.

`StudioStore` reads and writes the file. `StudioStore.create` makes a talk's first file; `StudioStore.open` only follows one, and never makes or migrates it, so a file git is checking out is left alone until it is whole. Every connection keeps its rollback journal in memory, since a journal file next to the database would outlive a checkout and be played into the new file. `StudioSetting` lists every setting in one place and turns rows into the framework's `Overrides`.

The store needs SQLite through `dart:ffi`, so it runs on desktop and in the command line. `package:presentor_studio/studio_settings.dart` holds only the settings and runs everywhere, also on the web, where a build carries the settings in place of the file.
