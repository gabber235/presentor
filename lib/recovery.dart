/// Optional memory for scripts: chosen signals of a player that survive a
/// crash or a restart of the app. See `doc/recovery.md`.
library;

export "src/recovery/saved_signal.dart" show SavedCodec, SavedSignal;
export "src/recovery/script_recovery.dart";
