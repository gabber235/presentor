import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands that tidy a studio file: sounds no clip plays, and conflicts
/// no other command settles.
extension StudioUpkeepCommands on StudioFolder {
  /// Removes the sounds no clip plays, with their audio.
  void soundPrune(String id) {
    final talk = this.talk(id);
    if (!StudioStore.exists(talk.studioFile)) {
      stdout.writeln("$id has no studio file, so no sound to prune.");
      return;
    }
    final unsettled = talk.readStudio((store) => store.unsettled);
    if (unsettled.isNotEmpty) {
      stderr
        ..writeln(
          "A prune cannot know every sound $id needs, so it removed none:",
        )
        ..writeln([for (final line in unsettled) "  $line"].join("\n"))
        ..writeln(
          "Resolve each conflict (presentor studio check $id names how) or "
          "remove the rows that do not read, then prune again.",
        );
      throw const CommandException.reported(64);
    }
    final store = writable(talk);
    final List<StudioSound> pruned;
    try {
      pruned = [
        for (final row
            in store.apply(store.pruning).undo.putsInto(StudioTable.sounds))
          StudioSound.ofRow(row),
      ];
    } finally {
      store.close();
    }
    if (pruned.isEmpty) {
      stdout.writeln("Every sound of $id is played by a clip; none removed.");
      return;
    }
    for (final sound in pruned) {
      final audio = File(p.join(talk.package.path, sound.file));
      if (audio.existsSync()) audio.deleteSync();
      stdout.writeln("Removed the sound ${sound.name} (${sound.file}).");
    }
  }

  /// Keeps ours of a value a merge left a conflict on.
  void resolve(String id, String table, String key, String? column) {
    final talk = this.talk(id);
    final List<Object?> row;
    try {
      row = (jsonDecode(key) as List).cast<Object?>();
    } on Object {
      throw FormatException(
        '"$key" is no row key; give it as JSON, such as ["tick"]',
      );
    }
    final store = writable(talk);
    try {
      final applied = store.apply(
        StudioChange(
          [],
          keptConflicts: [(table: table, row: row, column: column)],
        ),
      );
      if (applied.skipped.keptConflicts.isNotEmpty) {
        throw FormatException("No conflict on $table $key ${column ?? ""}");
      }
      stdout.writeln("Kept ours of $table $key ${column ?? ""}.");
    } finally {
      store.close();
    }
  }
}
