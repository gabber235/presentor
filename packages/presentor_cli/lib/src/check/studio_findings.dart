import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/check/check_finding.dart";
import "package:presentor_cli/src/run_tool.dart";
import "package:presentor_cli/src/studio/named_sounds.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// What is wrong with the settings and the sounds of a talk.
extension StudioFindings on StudioFolder {
  /// What of the studio file of [talk] nothing plays, cannot be read or is
  /// still to be chosen, where [timeline] is what a play of the talk reaches.
  List<CheckFinding> findingsIn(Talk talk, Map<String, Object?> timeline) {
    final id = talk.id;
    final store = talk.readStudio(
      (store) => (
        broken: store.broken,
        sounds: {
          ...store.layer.sounds,
          for (final conflict in store.conflicts)
            for (final hash in conflict.sounds) hash: ?store.sounds[hash],
        }.values.toList(),
        unplayed: store.unplayed,
        rows: store.rows,
      ),
    );
    List<Map<String, Object?>> rows(String key) => [
      for (final row in timeline[key] as List? ?? const [])
        (row as Map).cast<String, Object?>(),
    ];
    final lost = [
      for (final MapEntry(key: setting, value: keys)
          in (timeline["unreached"]! as Map).entries)
        for (final key in keys as List) "$key:$setting",
    ];
    final silent = rows("unreachedClips");
    final quiet = [
      for (final kind in timeline["silentKinds"] as List? ?? const []) "$kind",
    ];
    final gone = [
      for (final sound in store.sounds)
        if (!File(p.join(talk.package.path, sound.file)).existsSync()) sound,
    ];
    final unplayed = [...store.unplayed]
      ..removeWhere(NamedSounds.of([talk], report: timeline).has);
    final conflicts = this.conflicts(talk);

    CheckFinding problem(String what, Iterable<String> which, {String? fix}) =>
        CheckFinding(
          CheckLevel.problem,
          place: id,
          message: [what, for (final one in which) "  $one"].join("\n"),
          fix: fix,
        );

    return [
      for (final row in store.broken)
        problem(
          "settings: this row does not read, so nothing plays it:",
          ["$row"],
          fix: switch (row.table == StudioTable.conflicts.name
              ? ["resolve", id, row.table, jsonEncode(row.key)]
              : StudioTable.called(row.table)?.removeWords(id, row.key)) {
            final words? => shellCommand(["presentor", "studio", ...words]),
            null => null,
          },
        ),
      if (gone.isNotEmpty)
        problem(
          "sounds: the audio of these is not in the talk:",
          [for (final sound in gone) "${sound.name}: ${sound.file}"],
          fix: [
            "git lfs pull when it was never fetched, or bring it back from the "
                "commit before it was removed",
            for (final sound in gone)
              ?_restoreCommand(talk.package.path, sound),
          ].join("\n"),
        ),
      if (silent.isNotEmpty)
        problem(
          "sounds: these play with a key that no play reaches:",
          [
            for (final clip in silent)
              "${clip["id"]} (${clip["track"]}) on ${clip["key"]}",
          ],
          fix:
              "give each a key that presentor list $id shows, with\n"
              "presentor studio clip set $id <clip> key=<key>\n"
              "or remove them with\n"
              "${shellCommand(["presentor", "studio", "clip", "rm", id, for (final clip in silent) "${clip["id"]}"])}",
        ),
      if (quiet.isNotEmpty)
        problem(
          "sounds: the library has none of these kinds, so they play nothing:",
          [(quiet..sort()).join(", ")],
          fix:
              "presentor sounds add <kind> <file> source=.. license=.. "
              "author=.., or presentor sounds starter",
        ),
      if (rows("unknownPins") case final pins when pins.isNotEmpty)
        problem(
          "sounds: these are pinned to one the library does not have:",
          [for (final pin in pins) "${pin["key"]}: ${pin["sound"]}"],
          fix:
              "presentor studio pin $id <key> <sound> for another, or "
              "presentor studio unpin $id <key>",
        ),
      if (rows("emptyPicks") case final picks when picks.isNotEmpty)
        problem(
          "sounds: the cut of these leaves nothing to hear:",
          [for (final pick in picks) "${pick["key"]}: ${pick["sound"]}"],
          fix:
              "presentor studio clip set $id <key> in=.. out=.., or in= out= "
              "for no cut",
        ),
      if (lost.isNotEmpty)
        problem(
          "settings: no play reaches these:",
          lost,
          fix:
              "give them a key that presentor list $id shows, or remove them "
              "with\n"
              "${shellCommand(["presentor", "studio", "unset", id, ...lost])}",
        ),
      if (conflicts.isNotEmpty)
        problem("settings: a merge left choices to make:", [
          conflicts
              .reportIn(
                id,
                p.relative(talk.studioFile),
                GitMeeting.of(talk.package.path),
                rows: store.rows,
              )
              .trimRight()
              .replaceAll("\n", "\n  "),
        ]),
      if (unplayed.isNotEmpty)
        CheckFinding(
          CheckLevel.look,
          place: id,
          message: [
            "sounds: nothing plays these, which are kept until you remove them:",
            for (final sound in unplayed) "  ${sound.name}: ${sound.file}",
          ].join("\n"),
          fix: shellCommand(["presentor", "studio", "sound", "prune", id]),
        ),
      if (timeline["repeatedEffects"] case final Map<Object?, Object?> effects
          when effects.isNotEmpty)
        CheckFinding(
          CheckLevel.look,
          place: id,
          message: [
            "sounds: the same recording plays often:",
            for (final MapEntry(key: effect, value: often) in effects.entries)
              "  $effect ($often)",
          ].join("\n"),
          fix:
              "pitchSpread: 30 or alternatives on a script SoundTrack, or more "
              "recordings in the sound group",
        ),
    ];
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
