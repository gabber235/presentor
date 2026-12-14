import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_clips.dart";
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
beat, the time (at) of a mark, the value of a knob. It also holds the
talk's clips: audio in talks/<talk>/audio (kept in Git LFS) that plays
with a stage or beat. A stage with a voice clip and no hold holds until
the clip ends. The open launcher (presentor run) reads the file and plays
a change within a frame; presentor deck reads it too, and films the clips
into the sound of deck film; presentor build carries its settings and the
holds of voice clips into a built app or web page.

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
  check <talk>                  studio settings and clips no play reaches
                                and conflicts from a merge; exits non zero
                                when there are any

Clips
  clip add <talk> <key> <file> [track=voice|sound|music] [offset=..]
           [gain=..] [in=..] [out=..] [id=..]
                                copies the audio into talks/<talk>/audio,
                                measures its length and ties it to a stage
                                (voice) or a stage or beat (sound, music);
                                a loop key without #round plays every round.
                                Default track voice, id the file's name. A
                                sound without in or out is trimmed where it
                                is silent at its edges. offset moves it from
                                its key (-40ms, 0.2s), gain in dB (-6dB),
                                in and out trim it (out=end for its end)
  clip set <talk> <id> <field>=<value> [<field>=<value>]... [<id> ...]
                                changes clips: key, track, offset, gain, in,
                                out; all are written at once or none
  clip rm <talk> <id>...        removes clips, and their audio once no clip
                                plays it; all or none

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
  presentor studio clip add starlink TcpSlide/drops drops.wav
  presentor studio clip set starlink drops offset=-0.2s gain=-3dB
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
    case ("clip", >= 3) when rest.first == "add":
      await command.clipAdd(rest[1], rest.skip(2).toList());
    case ("clip", >= 4) when rest.first == "set":
      await command.clipSet(rest[1], rest.skip(2).toList());
    case ("clip", >= 3) when rest.first == "rm":
      await command.clipRm(rest[1], rest.skip(2).toList());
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
    final (count, clips) = talk.readStudio(
      (store) => (store.settings.cells.length, store.clips),
    );
    final conflicts = _conflicts(talk);
    final out = await _timeline([id]);
    if (out == null) return;
    final json = _json(out);
    final unreached = (json["unreached"]! as Map).cast<String, List>();
    final lost = [
      for (final MapEntry(key: setting, value: keys) in unreached.entries)
        for (final key in keys) "$key:$setting",
    ];
    final keys = StudioKeys.fromTimeline(json);
    final silent = [
      for (final clip in clips)
        if (!reachesClip(keys, clip)) clip,
    ];
    if (lost.isEmpty && conflicts.isEmpty && silent.isEmpty) {
      stdout.writeln(
        "ok: every one of the $count studio settings and ${clips.length} "
        "clips of $id is reached, and no merge left a conflict.",
      );
      return;
    }
    if (silent.isNotEmpty) {
      stderr
        ..writeln("These clips of $id play with a key no play reaches:")
        ..writeln(
          [
            for (final clip in silent)
              "  ${clip.id} (${clip.track.name}) on ${clip.key}",
          ].join("\n"),
        )
        ..writeln(
          "Tie them to a key presentor studio show lists with clip set "
          "<id> key=<key> (a voice clip to a stage), or remove them with "
          "${shellCommand(["presentor", "studio", "clip", "rm", id, for (final clip in silent) clip.id])}",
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
        studioConflictReport(id, p.relative(talk.studioFile), [
          for (final (conflict, _) in conflicts) conflict,
        ]),
      );
    }
    exitCode = 1;
  }
}

extension on _StudioCommand {
  /// Says [error] and that nothing was written, and exits with 64.
  void _refuse(FormatException error) {
    stderr.writeln("${error.message}\nNothing was written.");
    exitCode = 64;
  }

  Future<void> clipAdd(String id, List<String> words) async {
    final talk = await _talk(id);
    final ClipAddition addition;
    try {
      addition = parseClipAdd(words);
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final source = File(addition.file);
    if (!source.existsSync()) {
      _refuse(FormatException("No audio file at ${addition.file}"));
      return;
    }
    talk.upgradeStudio();
    final out = await _timeline([id]);
    if (out == null) return;
    final keys = StudioKeys.fromTimeline(_json(out));
    final folder = talk.package.path;
    final StudioClip clip;
    try {
      final length = source.audioLength;
      final taken = talk.readStudio((store) => store.clips).map((c) => c.id);
      final clipId = addition.id ?? clipIdFor(source.path, taken);
      if (taken.contains(clipId)) {
        throw FormatException(
          'The talk has a clip "$clipId" already; give this one its own id=',
        );
      }
      clip = clipOf(
        addition,
        id: clipId,
        file: audioTargetFor(folder, source.path),
        length: length,
        sounding: addition.track == ClipTrack.sound
            ? source.sounding(length)
            : null,
      );
      checkClipKey(keys, clip);
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final target = File(p.join(folder, clip.file));
    final copied = !target.existsSync();
    if (copied) {
      target.parent.createSync(recursive: true);
      source.copySync(target.path);
    }
    final store = StudioStore.create(talk.studioFile);
    try {
      store.putClips([clip]);
    } on Object {
      if (copied) target.deleteSync();
      rethrow;
    } finally {
      store.close();
    }
    stdout.writeln(
      "Added the ${clip.track.name} clip ${clip.id} on ${clip.key}: "
      "${p.relative(target.path)}, ${clip.length.inMilliseconds}ms, plays "
      "${clip.trimIn.inMilliseconds}ms to "
      "${(clip.trimOut ?? clip.length).inMilliseconds}ms from "
      "${clip.offset.inMilliseconds}ms after its key, ${clip.gain}dB.",
    );
  }

  Future<void> clipSet(String id, List<String> words) async {
    final talk = await _talk(id);
    final List<(String, Map<ClipField, String>)> changes;
    try {
      changes = parseClipSet(words);
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    talk.upgradeStudio();
    final clips = {
      for (final clip in talk.readStudio((store) => store.clips)) clip.id: clip,
    };
    final changed = <String, StudioClip>{};
    final fields = <String, Set<ClipField>>{};
    StudioKeys? keys;
    try {
      for (final (clipId, values) in changes) {
        var clip =
            changed[clipId] ??
            clips[clipId] ??
            (throw FormatException(
              'The talk has no clip "$clipId"; its clips are '
              "${clips.isEmpty ? "none" : clips.keys.join(", ")}",
            ));
        for (final MapEntry(key: field, value: text) in values.entries) {
          clip = field.apply(clip, text);
        }
        changed[clipId] = clip;
        (fields[clipId] ??= {}).addAll(values.keys);
      }
      if (fields.values.any(
        (named) =>
            named.contains(ClipField.key) || named.contains(ClipField.track),
      )) {
        final out = await _timeline([id]);
        if (out == null) return;
        keys = StudioKeys.fromTimeline(_json(out));
        for (final clip in changed.values) {
          checkClipKey(keys, clip);
        }
      }
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final store = StudioStore.create(talk.studioFile);
    try {
      store.putClips(changed.values, fields: fields);
    } finally {
      store.close();
    }
    for (final clip in changed.values) {
      stdout.writeln(
        "Set ${[for (final field in fields[clip.id]!) "${field.word}=${field.show(clip)}"].join(" ")} "
        "of the clip ${clip.id}.",
      );
    }
    stdout.writeln(
      "Wrote ${changed.length} clips to ${p.relative(talk.studioFile)}.",
    );
  }

  Future<void> clipRm(String id, List<String> ids) async {
    final talk = await _talk(id);
    final clips = {
      for (final clip in talk.readStudio((store) => store.clips)) clip.id: clip,
    };
    final unknown = [
      for (final clipId in ids)
        if (!clips.containsKey(clipId)) clipId,
    ];
    if (unknown.isNotEmpty) {
      _refuse(
        FormatException(
          "The talk has no clip ${unknown.join(", ")}; its clips are "
          "${clips.isEmpty ? "none" : clips.keys.join(", ")}",
        ),
      );
      return;
    }
    talk.upgradeStudio();
    final store = StudioStore.create(talk.studioFile);
    final List<StudioClip> left;
    try {
      store.removeClips(ids);
      left = store.clips;
    } finally {
      store.close();
    }
    final playing = {for (final clip in left) clip.file};
    for (final clipId in ids) {
      final file = clips[clipId]!.file;
      final audio = File(p.join(talk.package.path, file));
      final gone =
          !playing.contains(file) &&
          p.isWithin(audioFolder, file) &&
          audio.existsSync();
      if (gone) audio.deleteSync();
      stdout.writeln(
        "Removed the clip $clipId${gone ? " and its audio $file" : ""}.",
      );
    }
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
