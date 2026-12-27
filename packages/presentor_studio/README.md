# presentor_studio

[Presentor](https://github.com/gabber235/presentor) stores a talk's Studio settings in `talks/<talk>/studio.db`. Commit this SQLite file to Git.

Each setting pairs a key and a name with a value. Examples include a stage's `hold`, a beat's `length` or `wait` and a mark's `at`. The `conflicts` table keeps unresolved Git changes until you write the affected cell.

`StudioStore` reads and writes settings as `Overrides` from `presentor_timing`.

* `StudioStore.create` makes the first file.
* `StudioStore.open` follows an existing file without changing it. If Git is still writing the file, the next refresh checks again.
* `StudioStore.read` reads a file once.

If the file is damaged or uses another schema, `StudioFileException` explains how to recover.

One writer at a time locks the file. A busy file can report `StudioFileProblem.locked`. Wait for the other writer and read the file again before changing it.

A damaged file can be recovered in [Studio](https://github.com/gabber235/presentor/blob/main/doc/studio.md#save-and-recover). Keep the last good copy in Git.

The desktop app and CLI use SQLite through `dart:ffi`. Web builds include the settings directly. They use the pure Dart types from `presentor_timing`.
