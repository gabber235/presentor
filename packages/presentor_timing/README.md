# presentor_timing

The pure Dart part of [Presentor](https://github.com/gabber235/presentor)'s timing, shared by the framework, the studio file and the command line:

- `ScriptKey`: how the keys of stages, beats and marks are built from names, such as `Launch/fall/bounce#2/drop@hit`, and how an entry without rounds covers every round.
- `Overrides`: the values that replace those of the code, by key: knob values, beat lengths, mark times and stage holds.
- Short ways to write durations, such as `500.ms` and `2.seconds`.

The `presentor` package exports all of it, so talk code imports only `package:presentor/presentor.dart`.
