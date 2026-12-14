/// The keys and override values of Presentor, in pure Dart: how stages,
/// beats and marks are named ([ScriptKey]), what can be set for a key
/// ([StudioSetting]), the one map of cells a deck plays with in place of
/// its code ([Overrides]), the sounds of a talk and the clips that place
/// them on a key ([StudioClip]), what a studio file gives a deck with the
/// holds its voice clips give ([StudioLayer]), where clips play for the
/// stages and beats a play starts ([placeClips]), and short ways to write
/// durations, such as `500.ms`.
library;

export "src/durations.dart";
export "src/overrides.dart";
export "src/script_key.dart";
export "src/studio_clip.dart";
export "src/studio_setting.dart";
export "src/studio_table.dart";
