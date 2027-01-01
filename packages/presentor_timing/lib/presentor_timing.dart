/// The keys and override values of Presentor, in pure Dart: how stages,
/// beats and marks are named ([ScriptKey]), what can be set for a key
/// ([StudioSetting]), the one map of cells a deck plays with in place of
/// its code ([Overrides]), the sounds of a talk and the clips that place
/// them on a key ([StudioClip]), what a studio file gives a deck with the
/// holds its voice clips give ([StudioLayer]), one edit of that file
/// ([StudioChange]) and what writing it does ([StudioRows.apply]), the
/// notes of the presenter in it ([StudioNote]), where clips play for the stages and beats a play
/// starts ([placeClips]), how loud they play against the voice
/// ([SoundBalance]), how they mix ([ClipMix]), how far a film being made is
/// ([FilmProgress]), the frames of a talk ([framesPerSecond]), how long its
/// rehearsals took ([RehearsalHistory]), the names under which `presentor` gives the launcher what
/// it runs ([LauncherDefine], [AppAssets]), and short ways to
/// write durations, such as `500.ms`. Sound kinds a talk names in code
/// ([SoundKind]) play picks of the folder's sound library ([SoundLibrary]).
library;

export "src/bed_mix.dart";
export "src/clip_mix.dart";
export "src/durations.dart";
export "src/film_progress.dart";
export "src/frame_grid.dart";
export "src/kept_picture.dart";
export "src/launcher_names.dart";
export "src/overrides.dart";
export "src/placed_clip.dart";
export "src/rehearsal_history.dart";
export "src/script_key.dart";
export "src/sound_balance.dart";
export "src/sound_kind.dart";
export "src/sound_library.dart";
export "src/studio_change.dart";
export "src/studio_clip.dart";
export "src/studio_conflict.dart";
export "src/studio_layer.dart";
export "src/studio_meeting.dart";
export "src/studio_note.dart";
export "src/studio_rows.dart";
export "src/studio_setting.dart";
export "src/studio_sound.dart";
export "src/studio_table.dart";
