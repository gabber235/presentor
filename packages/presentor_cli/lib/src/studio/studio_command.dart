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
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";

/// One cell `presentor studio set` writes: a key, the setting it names
/// and the value as written, such as `6s`.
typedef StudioAssignment = ({String key, StudioSetting setting, String text});

/// The cells [words] name, as `presentor studio set` takes them after the
/// talk: a key, then one or more `<setting>=<value>` for it, then the next
/// key, such as `Launch/intro hold=6s Launch/intro/rise length=1.4s`.
///
/// Throws a [FormatException] saying what is wrong: no words, a setting
/// before any key, a key without a setting, or a setting no one knows.
List<StudioAssignment> parseStudioSet(List<String> words) {
  final cells = <StudioAssignment>[];
  String? key;
  var named = true;
  for (final word in words) {
    final assignment = _assignment.firstMatch(word);
    if (assignment == null) {
      if (!named) throw _unnamed(key!);
      key = word;
      named = false;
      continue;
    }
    final name = assignment[1]!;
    final setting =
        StudioSetting.named(name) ??
        (throw FormatException(
          'No setting is called "$name"; the settings are '
          "${StudioSetting.values.map((setting) => setting.name).join(", ")}",
        ));
    if (key == null) {
      throw FormatException(
        'The setting "$word" comes before any key; name the key first, such '
        "as <key> $word",
      );
    }
    cells.add((key: key, setting: setting, text: assignment[2]!));
    named = true;
  }
  if (key == null) {
    throw const FormatException("Name at least one key and its setting");
  }
  if (!named) throw _unnamed(key);
  return cells;
}

final _assignment = RegExp(r"^([A-Za-z]\w*)=(.*)$");

FormatException _unnamed(String key) => FormatException(
  'Name the setting of "$key", such as $key hold=6s; the settings are '
  "${StudioSetting.values.map((setting) => setting.name).join(", ")}",
);

/// The cells [words] name, as `presentor studio unset` takes them after
/// the talk: a key alone for every setting of it, or `<key>:<setting>` for
/// one, such as `Launch/intro:hold`.
List<(String, StudioSetting?)> parseStudioUnset(List<String> words) => [
  for (final word in words)
    switch (word.lastIndexOf(":")) {
      final at when at > 0 => switch (StudioSetting.named(
        word.substring(at + 1),
      )) {
        final setting? => (word.substring(0, at), setting),
        null => (word, null),
      },
      _ => (word, null),
    },
];

/// Writes [cells] into the studio file [db] in one transaction, after
/// checking that the play reaches each key with a kind that takes its
/// setting ([StudioKeys.check]) and reading each value. Writing a cell
/// resolves its conflict from a merge. Makes the file when the talk has
/// none yet, and brings an older one up to date. Returns what it wrote, in
/// the order given.
///
/// Throws a [FormatException], and writes nothing, for a key no play
/// reaches, a setting its kind does not take, or a value that does not
/// read as one.
Map<StudioCell, Object> studioSet(
  String db,
  StudioKeys keys,
  List<StudioAssignment> cells,
) {
  final values = <StudioCell, Object>{};
  for (final (:key, :setting, :text) in cells) {
    keys.check(key, setting);
    values[setting.on(key)] = setting.value.parse(text);
  }
  final store = StudioStore.create(db);
  try {
    store.write(values);
  } finally {
    store.close();
  }
  return values;
}

/// Removes [cells] from the studio file [db] ([StudioStore.unset]), and
/// resolves their conflicts, in one transaction, after bringing an older
/// file up to date; returns how many settings it removed. A talk without a
/// studio file has none to remove.
int studioUnset(String db, List<(String, StudioSetting?)> cells) {
  if (!StudioStore.exists(db)) return 0;
  final store = StudioStore.create(db);
  try {
    return store.unset(cells);
  } finally {
    store.close();
  }
}

/// How to call `presentor studio`.
const studioUsage = """
presentor studio <command> [arguments]

The settings a talk's studio file (talks/<talk>/studio.db) gives over its
code, one row per key and setting: the hold of a stage, the length of a
beat, the time (at) of a mark, the value of a knob. The open launcher
(presentor run) reads the file and plays a change within a frame;
presentor deck reads it too, and presentor build carries its settings into
a built app or web page.

For people and agents
  show <talk> [--json]          every stage, beat and mark with its start,
                                its hold, length or at, whether each comes
                                from the code or the studio, and any
                                conflicts a merge left
  set <talk> <key> <setting>=<value> [<setting>=<value>]... [<key> ...]
                                sets each named setting of each key: hold
                                of a stage, length of a beat, at of a mark
                                (beat@mark); a loop key without #round sets
                                every round. Values: 6s, 1.5s, 1500ms. One
                                play checks every key, and all are written
                                at once or none
  unset <talk> <key>[:<setting>]...
                                back to the values of the code: every
                                setting of a key, or the one named
  check <talk>                  studio settings no play reaches and
                                conflicts from a merge; exits non zero when
                                there are any

A write (set or unset) first brings a studio file of an older Presentor up
to date.

For git (presentor setup sync wires them; presentor doctor checks)
  merge <base> <ours> <theirs> [<path>]   three way row merge driver; keeps
                                          conflicts in the file's conflicts
                                          table
  merge-inner <base> <ours> <theirs>      merge of criss cross merge bases
  clean <path>                            clean filter: the file under a lock
  textconv <path>                         one line per cell, for git diff

Examples (the starlink example talk)
  presentor studio show starlink
  presentor studio set starlink TcpSlide/drops hold=6s
  presentor studio set starlink TcpSlide/drops hold=6s BackOnThePlaneSlide/thanks hold=4s
  presentor studio unset starlink TcpSlide/drops:hold
""";

/// Runs `deck timeline` with [arguments] for a talk, with its studio
/// settings, and returns the folder of its report, or null (after saying
/// why) when it did not run.
typedef StudioTimelineRun = Future<Directory?> Function(List<String> arguments);

/// `presentor studio`; see [studioUsage]. [folder] and [timeline] stand
/// in for the talks folder found from the working folder and for
/// `presentor deck timeline`, such as in a test.
///
/// A studio file that cannot be read throws a [StudioFileException], which
/// the command line prints as its message.
Future<void> runStudio(
  List<String> arguments, {
  TalksFolder? folder,
  StudioTimelineRun? timeline,
}) async {
  final command = _StudioCommand(folder, timeline ?? _deckTimeline);
  final name = arguments.firstOrNull;
  final rest = arguments.skip(1).toList();
  switch ((name, rest.length)) {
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
      await command.show(rest);
    case ("set", >= 3):
      await command.set(rest.first, rest.skip(1).toList());
    case ("unset", >= 2):
      await command.unset(rest.first, rest.skip(1).toList());
    case ("check", 1):
      await command.check(rest.single);
    case ("help" || "-h" || "--help", _):
      stdout.write(studioUsage);
    default:
      stderr.write(studioUsage);
      exitCode = 64;
  }
}

Future<Directory?> _deckTimeline(List<String> arguments) async {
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
  return deckRun(request);
}

Map<String, Object?> _json(Directory out) =>
    jsonDecode(File(p.join(out.path, "report.json")).readAsStringSync())
        as Map<String, Object?>;

class _StudioCommand {
  _StudioCommand(this._folder, this._timeline);

  final TalksFolder? _folder;
  final StudioTimelineRun _timeline;

  Future<Talk> _talk(String id) async {
    final folder = _folder ?? await TalksFolder.find();
    return folder.talk(id) ??
        (throw TalksFolderException(
          'Unknown talk "$id"; known: '
          "${folder.talks.map((talk) => talk.id).join(", ")}",
        ));
  }

  /// The conflicts a merge left in the studio file of [talk], each with the
  /// commands that resolve it.
  List<(StudioConflict, ({String takeTheirs, String keepOurs}))> _conflicts(
    Talk talk,
  ) => [
    for (final conflict in talk.readStudio((store) => store.conflicts))
      (
        conflict,
        studioConflictCommands(talk.id, p.relative(talk.studioFile), conflict),
      ),
  ];

  Future<void> show(List<String> arguments) async {
    final talk = await _talk(arguments.first);
    final conflicts = _conflicts(talk);
    final out = await _timeline(arguments);
    if (out == null) return;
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
      "\n${studioConflictReport(talk.id, p.relative(talk.studioFile), [for (final (conflict, _) in conflicts) conflict])}",
    );
  }

  Future<void> set(String id, List<String> words) async {
    final talk = await _talk(id);
    final List<StudioAssignment> cells;
    try {
      cells = parseStudioSet(words);
    } on FormatException catch (error) {
      stderr.writeln("${error.message}\nNothing was written.");
      exitCode = 64;
      return;
    }
    talk.upgradeStudio();
    final out = await _timeline([id]);
    if (out == null) return;
    final db = talk.studioFile;
    try {
      final written = studioSet(db, StudioKeys.fromTimeline(_json(out)), cells);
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

  Future<void> unset(String id, List<String> words) async {
    final talk = await _talk(id);
    final db = talk.studioFile;
    final removed = studioUnset(db, parseStudioUnset(words));
    stdout.writeln(
      removed > 0
          ? "${words.join(", ")}: back to the values of the code "
                "($removed settings removed from ${p.relative(db)})."
          : "${p.relative(db)} has no setting for ${words.join(", ")}.",
    );
  }

  Future<void> check(String id) async {
    final talk = await _talk(id);
    final count = talk.readStudio((store) => store.overrides.cells.length);
    final conflicts = _conflicts(talk);
    final out = await _timeline([id]);
    if (out == null) return;
    final unreached = (_json(out)["unreached"]! as Map).cast<String, List>();
    final lost = [
      for (final MapEntry(key: setting, value: keys) in unreached.entries)
        for (final key in keys) "$key:$setting",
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
          "with ${shellCommand(["presentor", "studio", "unset", id, ...lost])}",
        );
    }
    if (conflicts.isNotEmpty) {
      stderr.write(
        studioConflictReport(id, p.relative(talk.studioFile), [
          for (final (conflict, _) in conflicts) conflict,
        ]),
      );
    }
    exitCode = 1;
  }
}

/// The clean filter: drains what git sends, then gives it the file at
/// [path] read under a shared lock ([studioClean]). When the copy fails,
/// such as when a writer holds the lock past the busy timeout, it says so
/// and exits non zero, so git reports it instead of storing a copy that
/// may be halfway written.
Future<void> _clean(String path) async {
  final sent = await stdin.fold<List<int>>(
    [],
    (all, chunk) => all..addAll(chunk),
  );
  try {
    stdout.add(studioClean(path, sent));
  } on SqliteException catch (error) {
    stderr.writeln(
      "presentor studio clean: could not copy $path under a lock "
      "(${error.message}); nothing was staged. Try git add again.",
    );
    exitCode = 1;
  }
}
