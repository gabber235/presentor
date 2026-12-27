/// Performance takes in pure Dart: what one performance of a talk did
/// ([PerformanceTake]), how it is written so a crash loses little
/// ([encodeTakeBatch], [readTakeLog]), edits that never touch the recording
/// ([TakeBranch]), the edited performance on an output clock
/// ([ResolvedTake]) and what of it may be shared ([PublicTake]).
library;

export "src/takes/take.dart";
export "src/takes/take_audio.dart";
export "src/takes/take_branch.dart";
export "src/takes/take_edit.dart";
export "src/takes/take_log.dart";
export "src/takes/take_public.dart";
export "src/takes/take_resolved.dart";
export "src/takes/take_sound.dart";
export "src/takes/take_traversal.dart";
