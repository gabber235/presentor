# presentor_timing

The pure Dart part of [Presentor](https://github.com/gabber235/presentor)'s timing, shared by the framework, the studio file and the command line:

- `ScriptKey`: how the keys of stages, beats and marks are built from names, such as `Launch/fall/bounce#2/drop@hit`, and how an entry without rounds covers every round.
- `StudioSetting`: what can be set for a key (`hold` of a stage, `length` of a beat, `wait` before a beat, `at` of a mark, `knob` by its name), each with the kind of key it is for and the kind of value it holds. A new setting is one member there.
- `Overrides`: the values that replace those of the code, one map of cells `(key, setting) -> value`, with its JSON form for builds.
- Short ways to write durations, such as `500.ms` and `2.seconds`.

The `presentor` package exports all of it, so talk code imports only `package:presentor/presentor.dart`.
