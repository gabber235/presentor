/// Performance takes: recording what a running [Presentor] did and playing it
/// back with the same deck. See `doc/takes.md`.
library;

import "package:presentor/src/presentation/presentor.dart";

export "package:presentor_timing/takes.dart";

export "src/platform/settings_folder.dart"
    show userDataFolder, userSettingsFolder;
export "src/presentation/take_outcome_editor.dart";
export "src/presentation/take_recorder.dart";
export "src/presentation/take_scripts.dart";
export "src/presentation/take_signals.dart";
export "src/presentation/take_slide.dart";
