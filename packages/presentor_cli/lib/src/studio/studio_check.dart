import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/named_sounds.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// `presentor studio check`.
extension StudioCheck on StudioFolder {
  /// Names what of the studio file nothing plays or cannot be read, and exits
  /// with 1 when there is any.
  Future<void> check(String id) async {
    final talk = this.talk(id);
    final (count, clips, broken, sounds, unplayed) = talk.readStudio(
      (store) => (
        store.settings.cells.length,
        store.clips.length,
        store.broken,
        {
          ...store.layer.sounds,
          for (final conflict in store.conflicts)
            for (final hash in conflict.sounds) hash: ?store.sounds[hash],
        }.values.toList(),
        store.unplayed,
      ),
    );
    final gone = [
      for (final sound in sounds)
        if (!File(p.join(talk.package.path, sound.file)).existsSync()) sound,
    ];
    final conflicts = this.conflicts(talk);
    final out = await timeline([id]);
    final json = out.json;
    final unreached = (json["unreached"]! as Map).cast<String, List>();
    final lost = [
      for (final MapEntry(key: setting, value: keys) in unreached.entries)
        for (final key in keys) "$key:$setting",
    ];
    final silent = (json["unreachedClips"]! as List).cast<Map>();
    final quiet = [...?(json["silentKinds"] as List?)?.cast<String>()];
    final lostPins = [...?(json["unknownPins"] as List?)?.cast<Map>()];
    final empty = [...?(json["emptyPicks"] as List?)?.cast<Map>()];
    unplayed.removeWhere(NamedSounds.of([talk], report: json).has);
    if (unplayed.isNotEmpty) {
      stdout
        ..writeln("Nothing of $id plays these sounds, kept until a prune:")
        ..writeln(
          [
            for (final sound in unplayed) "  ${sound.name}: ${sound.file}",
          ].join("\n"),
        )
        ..writeln(
          "Remove what is not needed with "
          "${shellCommand(["presentor", "studio", "sound", "prune", id])}",
        );
    }
    if (lost.isEmpty &&
        conflicts.isEmpty &&
        silent.isEmpty &&
        quiet.isEmpty &&
        lostPins.isEmpty &&
        empty.isEmpty &&
        broken.isEmpty &&
        gone.isEmpty) {
      stdout.writeln(
        "ok: every one of the $count studio settings and $clips clips of $id "
        "is reached and reads, its audio is there, and no merge left a "
        "conflict.",
      );
      return;
    }
    if (broken.isNotEmpty) {
      stderr.writeln("These rows of $id do not read, so nothing plays them:");
      for (final row in broken) {
        final remove = row.table == StudioTable.conflicts.name
            ? ["resolve", id, row.table, jsonEncode(row.key)]
            : StudioTable.called(row.table)?.removeWords(id, row.key);
        stderr.writeln(
          "  $row${remove == null ? "" : "\n    remove it: ${shellCommand(["presentor", "studio", ...remove])}"}",
        );
      }
    }
    if (gone.isNotEmpty) {
      stderr
        ..writeln("The audio of these sounds of $id is not in the talk:")
        ..writeln(
          [
            for (final sound in gone)
              "  ${sound.name}: ${sound.file}"
                  "${switch (_restoreCommand(talk.package.path, sound)) {
                    final command? => "\n    bring it back: $command",
                    null => "",
                  }}",
          ].join("\n"),
        )
        ..writeln(
          "Bring it with git lfs pull when it was never fetched, or from the "
          "commit before it was removed, such as by a prune on another "
          "branch, with the command printed for it.",
        );
    }
    if (silent.isNotEmpty) {
      stderr
        ..writeln(
          "These clips of $id play with a key no play reaches, or for a "
          "pick, a key no sound of a beat hits:",
        )
        ..writeln(
          [
            for (final clip in silent)
              "  ${clip["id"]} (${clip["track"]}) on ${clip["key"]}",
          ].join("\n"),
        )
        ..writeln(
          "Tie them to a key presentor studio show lists with clip set "
          "<id> key=<key> (a voice to a stage), or remove them with "
          "${shellCommand(["presentor", "studio", "clip", "rm", id, for (final clip in silent) "${clip["id"]}"])}",
        );
    }
    if (quiet.isNotEmpty) {
      stderr
        ..writeln(
          "These sound kinds $id hits have no sounds in the library, so they "
          "play nothing:",
        )
        ..writeln([for (final kind in quiet) "  $kind"].join("\n"))
        ..writeln(
          "Give them sounds with presentor sounds add <kind> <file> "
          "source=.. license=.. author=.., or presentor sounds starter.",
        );
    }
    if (lostPins.isNotEmpty) {
      stderr
        ..writeln(
          "These picks of $id pin a sound the folder's library does not "
          "have, so they play nothing:",
        )
        ..writeln(
          [
            for (final pin in lostPins) "  ${pin["key"]}: ${pin["sound"]}",
          ].join("\n"),
        )
        ..writeln(
          "Pin another sound with presentor studio pin $id <key> <sound>, or "
          "free them with presentor studio unpin $id <key>.",
        );
    }
    if (empty.isNotEmpty) {
      stderr
        ..writeln(
          "The cut of these picks of $id keeps nothing of the sound they "
          "play, so they play nothing:",
        )
        ..writeln(
          [
            for (final pick in empty) "  ${pick["key"]}: ${pick["sound"]}",
          ].join("\n"),
        )
        ..writeln(
          "Set a cut within the sound with presentor studio clip set $id "
          "<key> in=.. out=.., or clear it with in= out=.",
        );
    }
    if (lost.isNotEmpty) {
      stderr
        ..writeln("These studio settings of $id are reached by no play:")
        ..writeln([for (final line in lost) "  $line"].join("\n"))
        ..writeln(
          "Rename them to a key presentor studio show lists, or remove them "
          "with ${shellCommand(["presentor", "studio", "unset", id, ...lost])}",
        );
    }
    if (conflicts.isNotEmpty) {
      stderr.write(
        [for (final (conflict, _) in conflicts) conflict].reportIn(
          id,
          p.relative(talk.studioFile),
          GitMeeting.of(talk.package.path),
          rows: talk.readStudio((store) => store.rows),
        ),
      );
    }
    throw const CommandException.reported(1);
  }
}

/// The command that brings back the audio of [sound] of the talk at [folder]
/// from the last commit that held it, such as one removed by a prune on another
/// branch, or null when none did ([FilesOfGit.lastVersionOf]). It names the file
/// from the root of the repository, so it runs from any folder of it.
String? _restoreCommand(String folder, StudioSound sound) =>
    switch (Directory(folder).lastVersionOf(sound.file)) {
      (:final commit, :final path) => shellCommand([
        ...["git", "checkout", commit, "--", ":/$path"],
      ]),
      null => null,
    };
