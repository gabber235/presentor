# presentor_timing

The [Presentor](https://github.com/gabber235/presentor) framework, Studio and CLI share these timing types in pure Dart.

- `ScriptKey`: how the keys of stages, beats and marks are built from names, such as `Launch/fall/bounce#2/drop@hit`, and how an entry without rounds covers every round.
- `StudioSetting` defines the key and value types for each setting. Set `hold` on a stage, `length` or `wait` on a beat and `at` on a mark. Set a `knob` by name.
- `Overrides`: the values that replace those of the code, one map of cells `(key, setting) -> value`, with its JSON form for builds.
- Short ways to write durations, such as `500.ms` and `2.seconds`.

The `presentor` package exports all of it, so talk code imports only `package:presentor/presentor.dart`.
