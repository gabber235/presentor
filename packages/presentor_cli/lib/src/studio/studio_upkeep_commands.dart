import "dart:convert";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/named_sounds.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands that tidy a studio file: sounds nothing plays, and conflicts
/// no other command settles.
extension StudioUpkeepCommands on StudioFolder {
  /// Lists the sounds no clip, note or code of the talk [id] plays, and with
  /// [remove] removes them and their audio.
  Future<void> soundPrune(String id, {required bool remove}) async {
    final talk = this.talk(id);
    if (!StudioStore.exists(talk.studioFile)) {
      stdout.writeln("$id has no studio file, so no sound to prune.");
      return;
    }
    talk.readStudio((store) => _checkSettled(id, store.unsettled));
    final (unplayed, sounds) = talk.readStudio(
      (store) => (store.pruning, store.sounds),
    );
    final named = unplayed.isEmpty
        ? NamedSounds.none
        : NamedSounds.of([talk], report: (await timeline([id])).json);
    final pruning = named.leaveOut(unplayed, sounds: sounds);
    if (pruning.isEmpty) {
      stdout.writeln(
        "Every sound of $id is played by a clip, a note or its code; none "
        "removed.",
      );
      return;
    }
    if (!remove) {
      stdout.writeln(
        describePrune(
          pruning,
          sounds: sounds,
          command: shellCommand([
            ...["presentor", "studio", "sound", "prune", id, "--yes"],
          ]),
        ),
      );
      return;
    }
    final store = writable(talk);
    final List<StudioSound> pruned;
    try {
      pruned = store.prune((held) {
        _checkSettled(id, held.unsettled);
        return pruning.within(held.pruning);
      }, folder: talk.package.path);
    } finally {
      store.close();
    }
    for (final sound in pruned) {
      stdout.writeln("Removed the sound ${sound.name} (${sound.file}).");
    }
  }

  /// Refuses a prune of the talk [id] while [unsettled] keeps it from knowing
  /// every sound the talk needs.
  void _checkSettled(String id, List<String> unsettled) {
    if (unsettled.isEmpty) return;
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

  /// Settles the conflict a merge left on [column], or the whole row, of the
  /// row [key] of [table], and keeps what the file holds there.
  void resolve(String id, String table, String key, String? column) {
    final talk = this.talk(id);
    final List<Object?> row;
    try {
      row = (jsonDecode(key) as List).cast<Object?>();
    } on Object {
      throw FormatException(
        'Enter the row key as a JSON array, such as ["tick"]. Got "$key"',
      );
    }
    final conflicts = StudioTable.conflicts;
    final spot = table == conflicts.name
        ? row
        : [table, jsonEncode(row), column ?? ""];
    final named = [table, key, ?column].join(" ");
    final store = writable(talk);
    try {
      final applied = store.update((held) {
        final row = held.rows.held(conflicts, spot);
        if (row != null) {
          return StudioConflict.ofRow(row).keepingIn(held.rows);
        }
        if (held.rows.holds(conflicts, spot)) {
          return StudioChange([RowEdit(conflicts, spot, null)]);
        }
        throw FormatException("No choice left for $named");
      });
      stdout.writeln("Kept the current version of $named.");
      applied.saySettled();
    } finally {
      store.close();
    }
  }
}
