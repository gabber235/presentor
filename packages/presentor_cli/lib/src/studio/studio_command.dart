import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Writes [pairs] of a key and a value, such as `6s` or `1500ms`, into the
/// studio file [db] in one transaction, each value to the setting its key
/// takes: a stage key a hold, a beat key a length, a mark key a time
/// ([StudioSetting.of], with the kind [keys] gives the key). Writing a cell
/// resolves its conflict from a merge. Makes the file when the talk has
/// none yet. Returns what it wrote, in the order given.
///
/// Throws a [FormatException], and writes nothing, for a key no play
/// reaches or a value that does not read as one.
Map<StudioCell, Object> studioSet(
  String db,
  StudioKeys keys,
  List<(String, String)> pairs,
) {
  final values = <StudioCell, Object>{
    for (final (key, text) in pairs)
      if (StudioSetting.of(keys.kindOf(key)) case final setting)
        (key: key, setting: setting): setting.value.parse(text),
  };
  final store = StudioStore.create(db);
  try {
    store.write(values);
  } finally {
    store.close();
  }
  return values;
}

/// Removes every setting of each of [keys] from the studio file [db], and
/// resolves their conflicts, in one transaction; returns how many settings
/// it removed. A talk without a studio file has none to remove.
int studioUnset(String db, List<String> keys) {
  if (!File(db).existsSync()) return 0;
  final store = StudioStore.open(db);
  try {
    return store.unset(keys);
  } finally {
    store.close();
  }
}

/// How to call `presentor studio`.
const studioUsage = """
presentor studio <command> [arguments]

The settings a talk's studio file (talks/<talk>/studio.db) gives over its
code, one row per key and setting: the hold of a stage, the length of a
beat, the time of a mark. The open launcher (presentor run) reads the file
and plays a change within a frame; presentor deck reads it too, and
presentor build carries its settings into a built app or web page.

For people and agents
  show <talk> [--json]          every stage, beat and mark with its start,
                                length and hold, whether each comes from
                                the code or the studio, and any conflicts a
                                merge left
  set <talk> <key> <value> [<key> <value>]...
                                the key decides what it sets: a stage key
                                its hold, a beat key its length, beat@mark
                                the mark's time; a loop key without #round
                                sets every round. Values: 6s, 1.5s, 1500ms.
                                One play checks every key, and all are
                                written at once or none
  unset <talk> <key>...         back to the values of the code
  check <talk>                  studio rows no play reaches and conflicts
                                from a merge; exits non zero when there are
                                any

For git (presentor setup sync wires them; presentor doctor checks)
  merge <base> <ours> <theirs> [<path>]   three way row merge driver; keeps
                                          conflicts in the file's conflicts
                                          table
  merge-inner <base> <ours> <theirs>      merge of criss cross merge bases
  clean <path>                            clean filter: the file under a lock
  textconv <path>                         one line per cell, for git diff

Examples
  presentor studio show bits_and_binary
  presentor studio set bits_and_binary BaseComparisonSlide/decimaal 6s
  presentor studio set bits_and_binary BaseComparisonSlide/decimaal 6s HumanBitGameSlide/kaart_1/verschijnen 600ms
  presentor studio unset bits_and_binary BaseComparisonSlide/decimaal
""";

/// `presentor studio`; see [studioUsage].
Future<void> runStudio(List<String> arguments) async {
  final command = arguments.firstOrNull;
  final rest = arguments.skip(1).toList();
  switch ((command, rest.length)) {
    case ("merge", 3 || 4):
      exitCode = runStudioMerge(
        rest[0],
        rest[1],
        rest[2],
        rest.elementAtOrNull(3) ?? rest[1],
      );
    case ("merge-inner", 3):
      exitCode = runStudioMerge(
        rest[0],
        rest[1],
        rest[2],
        rest[1],
        inner: true,
      );
    case ("clean", 1):
      await _clean(rest.single);
    case ("textconv", 1):
      stdout.write(studioLines(rest.single));
    case ("show", >= 1):
      await _show(rest);
    case ("set", >= 3) when rest.length.isOdd:
      await _set(rest.first, [
        for (var index = 1; index < rest.length; index += 2)
          (rest[index], rest[index + 1]),
      ]);
    case ("unset", >= 2):
      final talk = await _talk(rest.first);
      final db = studioFileOf(talk);
      final keys = rest.skip(1).toList();
      final removed = studioUnset(db, keys);
      stdout.writeln(
        removed > 0
            ? "${keys.join(", ")}: back to the values of the code "
                  "($removed settings removed from ${p.relative(db)})."
            : "${p.relative(db)} has no setting for ${keys.join(", ")}.",
      );
    case ("check", 1):
      await _check(rest.single);
    case ("help" || "-h" || "--help", _):
      stdout.write(studioUsage);
    default:
      stderr.write(studioUsage);
      exitCode = 64;
  }
}

Future<Talk> _talk(String id) async {
  final folder = await TalksFolder.find();
  return folder.talk(id) ??
      (throw TalksFolderException(
        'Unknown talk "$id"; known: '
        "${folder.talks.map((talk) => talk.id).join(", ")}",
      ));
}

/// Runs `deck timeline` for the talk and options in [arguments], with the
/// talk's studio timings, and returns its output folder.
Future<Directory?> _timeline(List<String> arguments) async {
  final DeckRequest request;
  try {
    request = DeckRequest.parse(["timeline", ...arguments]);
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln()
      ..write(studioUsage);
    exitCode = 64;
    return null;
  }
  await _talk(request.deck ?? "");
  return deckRun(request);
}

Map<String, Object?> _json(Directory out) =>
    jsonDecode(File(p.join(out.path, "report.json")).readAsStringSync())
        as Map<String, Object?>;

/// The conflicts a merge left in the studio file of [talk], each with the
/// commands that resolve it.
List<(StudioConflict, ({String takeTheirs, String keepOurs}))> _conflicts(
  Talk talk,
) {
  final db = studioFileOf(talk);
  return [
    for (final conflict in readStudio(talk, (store) => store.conflicts))
      (conflict, studioConflictCommands(talk.id, p.relative(db), conflict)),
  ];
}

Future<void> _show(List<String> arguments) async {
  final out = await _timeline(arguments);
  if (out == null) return;
  final talk = await _talk(arguments.first);
  final conflicts = _conflicts(talk);
  if (arguments.contains("--json")) {
    stdout.writeln(
      const JsonEncoder.withIndent("  ").convert({
        ..._json(out),
        "conflicts": [
          for (final (conflict, commands) in conflicts)
            {
              "key": conflict.key,
              "setting": conflict.setting,
              "base": conflict.base,
              "ours": conflict.ours,
              "theirs": conflict.theirs,
              "takeTheirs": commands.takeTheirs,
              "keepOurs": commands.keepOurs,
            },
        ],
      }),
    );
    return;
  }
  stdout.write(File(p.join(out.path, "report.txt")).readAsStringSync());
  if (conflicts.isEmpty) return;
  stdout.write(
    "\n${studioConflictReport(talk.id, p.relative(studioFileOf(talk)), [for (final (conflict, _) in conflicts) conflict])}",
  );
}

Future<void> _set(String id, List<(String, String)> pairs) async {
  final talk = await _talk(id);
  final out = await _timeline([id]);
  if (out == null) return;
  final db = studioFileOf(talk);
  try {
    final written = studioSet(db, StudioKeys.fromTimeline(_json(out)), pairs);
    for (final MapEntry(key: (:key, :setting), :value) in written.entries) {
      stdout.writeln(
        "Set the ${setting.name} of $key to ${setting.value.show(value)}.",
      );
    }
    stdout.writeln("Wrote ${written.length} settings to ${p.relative(db)}.");
  } on FormatException catch (error) {
    stderr.writeln("${error.message}\nNothing was written.");
    exitCode = 64;
  }
}

Future<void> _check(String id) async {
  final talk = await _talk(id);
  final out = await _timeline([id]);
  if (out == null) return;
  final unreached = (_json(out)["unreached"]! as Map).cast<String, List>();
  final count = readStudio(talk, (store) => store.settings.length);
  final conflicts = _conflicts(talk);
  final lost = [
    for (final MapEntry(key: table, value: keys) in unreached.entries)
      for (final key in keys) "$table $key",
  ];
  if (lost.isEmpty && conflicts.isEmpty) {
    stdout.writeln(
      "ok: every one of the $count studio settings of $id is reached, and "
      "no merge left a conflict.",
    );
    return;
  }
  if (lost.isNotEmpty) {
    stderr
      ..writeln("These studio settings of $id are reached by no play:")
      ..writeln([for (final line in lost) "  $line"].join("\n"))
      ..writeln(
        "Rename them to a key presentor studio show lists, or remove them "
        "with presentor studio unset $id <key>...",
      );
  }
  if (conflicts.isNotEmpty) {
    stderr.write(
      studioConflictReport(id, p.relative(studioFileOf(talk)), [
        for (final (conflict, _) in conflicts) conflict,
      ]),
    );
  }
  exitCode = 1;
}

/// The clean filter: drains what git sends, then gives it the file at
/// [path] read under a shared lock, or what git sent when that is no
/// studio file.
Future<void> _clean(String path) async {
  final sent = await stdin.fold<List<int>>(
    [],
    (all, chunk) => all..addAll(chunk),
  );
  try {
    stdout.add(studioCleanCopy(path));
  } on Object {
    stdout.add(sent);
  }
}
