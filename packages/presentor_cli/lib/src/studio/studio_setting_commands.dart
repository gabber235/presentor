import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_cells.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands of a talk's settings.
extension StudioSettingCommands on StudioFolder {
  /// Lists what a play of a talk reaches, with its studio settings.
  Future<void> show(List<String> arguments) async {
    final talk = this.talk(arguments.first);
    final conflicts = this.conflicts(talk);
    final rows = talk.readStudio((store) => store.rows);
    final out = await timeline(arguments);
    if (arguments.contains("--json")) {
      stdout.writeln(
        const JsonEncoder.withIndent("  ").convert({
          ...out.json,
          "conflicts": [
            for (final (conflict, commands) in conflicts)
              conflict.toJsonWith(commands, rows),
          ],
        }),
      );
      return;
    }
    stdout.write(out.text);
    if (conflicts.isEmpty) return;
    stdout.write(
      "\n${conflicts.reportIn(talk.id, p.relative(talk.studioFile), GitMeeting.of(talk.package.path), rows: rows)}",
    );
  }

  /// Sets settings of the keys [words] name.
  Future<void> set(String id, List<String> words) async {
    final talk = this.talk(id);
    final cells = parseStudioSet(words);
    talk.upgradeStudio();
    final db = talk.studioFile;
    final rows = talk.readStudio((store) => store.rows);
    final keys = cells.every((cell) => rows.names(cell.setting.on(cell.key)))
        ? const StudioKeys({})
        : await this.keys(id);
    final written = studioSet(db, keys, cells);
    for (final MapEntry(key: (:key, :setting), :value) in written.entries) {
      stdout.writeln(
        setting == StudioSetting.knob
            ? "Set $key to ${setting.value.show(value)}."
            : "Set the ${setting.name} of $key to ${setting.value.show(value)}.",
      );
    }
    stdout.writeln("Wrote ${written.length} settings to ${p.relative(db)}.");
  }

  /// Gives the keys [words] name back to the code.
  void unset(String id, List<String> words) {
    final talk = this.talk(id);
    final db = talk.studioFile;
    final removed = studioUnset(db, parseStudioUnset(words));
    stdout.writeln(
      removed > 0
          ? "Restored the talk defaults for ${words.join(", ")}. Removed "
                "$removed setting${removed == 1 ? "" : "s"} from "
                "${p.relative(db)}."
          : "${p.relative(db)} has no setting for ${words.join(", ")}.",
    );
  }
}
