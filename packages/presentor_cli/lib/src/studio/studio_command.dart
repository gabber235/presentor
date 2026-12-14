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

/// Sets [key] of the studio file [db] to [duration], such as `6s` or
/// `1500ms` ([parseMoment]), as the kind [keys] gives it, and clears its
/// conflict from a merge report. Returns the kind.
///
/// Throws a [FormatException] for a key no play reaches or a duration
/// that does not read as one.
StudioKind studioSet(String db, StudioKeys keys, String key, String duration) {
  final kind = keys.kindOf(key);
  final value = parseMoment(duration);
  final store = StudioStore.create(db);
  try {
    store.set(kind, key, value);
  } finally {
    store.close();
  }
  resolveStudioConflicts(db, key);
  return kind;
}

/// Removes every row of [key] from the studio file [db] and clears its
/// conflict; returns whether there was one.
bool studioUnset(String db, String key) {
  final store = StudioStore.open(db);
  final bool removed;
  try {
    removed = store.unset(key);
  } finally {
    store.close();
  }
  resolveStudioConflicts(db, key);
  return removed;
}

/// How to call `presentor studio`.
const studioUsage = """
presentor studio <command> [arguments]

The timings a talk's studio file (talks/<talk>/studio.db) sets over its
code: stage holds, beat lengths and mark times, by key. An open launcher
sees every change within a frame; presenting, built apps and web play them
from the file presentor generate writes.

For people and agents
  show <talk> [--json]          every stage, beat and mark with its start,
                                length and hold, and whether each comes
                                from the code or the studio
  set <talk> <key> <duration>   the key decides what it sets: a stage key a
                                hold, a beat key a length, beat@mark a mark
                                time; a loop key without #round sets every
                                round. Durations: 6s, 1.5s, 1500ms
  unset <talk> <key>            back to the value of the code
  check <talk>                  studio rows that no play reaches; exits non
                                zero when there are any

For git (presentor setup sync wires them; presentor doctor checks)
  merge <base> <ours> <theirs> [<path>]   three way row merge driver
  merge-inner <base> <ours> <theirs>      merge of criss cross merge bases
  clean <path>                            clean filter: the file under a lock
  textconv <path>                         one line per cell, for git diff

Examples
  presentor studio show bits_and_binary
  presentor studio set bits_and_binary Intro/title 6s
  presentor studio set bits_and_binary Intro/title/rise@top 450ms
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
      final out = await _timeline(rest);
      if (out == null) return;
      final json = rest.contains("--json");
      stdout.write(
        File(
          p.join(out.path, "report.${json ? "json" : "txt"}"),
        ).readAsStringSync(),
      );
    case ("set", 3):
      await _set(rest[0], rest[1], rest[2]);
    case ("unset", 2):
      final talk = await _talk(rest[0]);
      final db = studioFileOf(talk);
      final removed = File(db).existsSync() && studioUnset(db, rest[1]);
      stdout.writeln(
        removed
            ? "${rest[1]} is back to the value of its code."
            : "${p.relative(db)} has no row for ${rest[1]}.",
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

Future<void> _set(String id, String key, String duration) async {
  final talk = await _talk(id);
  final out = await _timeline([id]);
  if (out == null) return;
  final db = studioFileOf(talk);
  try {
    final kind = studioSet(
      db,
      StudioKeys.fromTimeline(_json(out)),
      key,
      duration,
    );
    stdout.writeln(
      "Set the ${kind.name} of $key to ${parseMoment(duration).inMilliseconds}ms "
      "in ${p.relative(db)}.",
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  }
}

Future<void> _check(String id) async {
  final talk = await _talk(id);
  final out = await _timeline([id]);
  if (out == null) return;
  final unreached = (_json(out)["unreached"]! as Map).cast<String, List>();
  final rows = readStudio(talk);
  final lost = [
    for (final MapEntry(key: table, value: keys) in unreached.entries)
      for (final key in keys) "$table $key",
  ];
  if (lost.isEmpty) {
    final count = StudioKind.values.fold(
      0,
      (sum, kind) => sum + rows.of(kind).length,
    );
    stdout.writeln(
      "ok: every one of the $count studio rows of $id is reached.",
    );
    return;
  }
  stderr
    ..writeln("These studio rows of $id are reached by no play:")
    ..writeln([for (final line in lost) "  $line"].join("\n"))
    ..writeln(
      "Rename them to a key presentor studio show lists, or remove them "
      "with presentor studio unset $id <key>.",
    );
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
