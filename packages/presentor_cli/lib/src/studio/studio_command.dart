import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_clips.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/studio/studio_notes.dart";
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
    store.apply(
      StudioChange([
        for (final MapEntry(key: cell, :value) in values.entries)
          RowEdit.cell(cell, value),
      ]),
    );
  } finally {
    store.close();
  }
  return values;
}

/// Removes [cells] from the studio file [db], each a key with one setting
/// or with null every setting of the key (also those this Presentor does
/// not know), and resolves their conflicts, in one change
/// ([StudioStore.apply]), after bringing an older file up to date; returns
/// how many settings it removed. A talk without a studio file has none to
/// remove.
int studioUnset(String db, List<(String, StudioSetting?)> cells) {
  if (!StudioStore.exists(db)) return 0;
  final store = StudioStore.create(db);
  try {
    return store
        .apply(
          StudioChange([
            for (final (key, setting) in cells)
              if (setting != null) RowEdit.cell(setting.on(key), null),
            for (final (key, setting) in cells)
              if (setting == null) RowEdit.unset(key),
          ]),
        )
        .count;
  } finally {
    store.close();
  }
}

/// How to call `presentor studio`.
const studioUsage = """
presentor studio <command> [arguments]

The settings a talk's studio file (studio.db in the talk's folder) gives
over its code, one row per key and setting: the hold of a stage, the
length of a beat, the wait before it, the time (at) of a mark, the value
of a knob. It also
holds the talk's sounds, the audio files in the audio folder of the
talk's folder (kept in Git LFS), each named by the sha256 of its bytes,
with their measured length and where they sound, and its clips, which
place a sound on a stage or beat. The same audio is the same sound on
every branch, so a merge only ever conflicts on a clip. A voice is the one
clip of its stage, keyed by it; a stage with a voice and no hold holds
until the voice ends. Music starts once, the first time its key starts,
and plays on across stages until it ends or the next music takes over.
The open launcher (presentor run) reads the file and plays a change
within a frame; presentor deck reads it too, and films the clips into the
sound of deck film; presentor build carries the settings and clips into a
built app or web page.

For people and agents
  show <talk> [--json]          every stage, beat and mark with its start,
                                its hold, length or at, whether each comes
                                from the code, the studio or a voice, the
                                clips, and any conflicts a merge left
  set <talk> <key> <setting>=<value> [<setting>=<value>]... [<key> ...]
                                sets each named setting of each key: hold
                                of a stage, length of a beat, wait before a
                                beat starts, at of a mark (beat@mark); a
                                loop key without #round sets every round.
                                Values: 6s, 1.5s, 1500ms. One
                                play checks every key, and all are written
                                at once or none
  unset <talk> <key>[:<setting>]...
                                back to the values of the code: every
                                setting of a key, or the one named
  check <talk>                  studio settings and clips no play reaches,
                                rows that do not read, audio that is gone
                                and conflicts from a merge; exits non zero
                                when there are any. Names the sounds no
                                clip plays too, which is no failure

Clips and sounds
  clip add <talk> <key> <file> [track=voice|narration|sound|music] [id=..]
           [offset=..] [gain=..] [in=..] [out=..]
           [fadein=..] [fadeout=..] [fit=cut|stretch|whole]
           [length=..] [loop=yes] [until=<key>] [handover=..]
                                copies the audio into the talk's audio
                                folder, named by its sha256, measures it as
                                a sound (its length, and where it sounds)
                                and places it on a key. A
                                voice (the default track) goes on a stage,
                                keyed by it: a second voice on a stage
                                replaces the first. Narration spans stages
                                without changing their holds. Narration,
                                sound or music goes
                                on a stage, beat, mark, /time or /clip/<id>,
                                by its id= (default the
                                file's name); a loop key without #round
                                plays every round. A sound plays only where
                                it sounds; in and out cut it (auto: as its
                                track plays it, never past its end). offset
                                moves it from its key (-40ms, 0.2s), gain in
                                dB (-6dB), fadein and fadeout how long it
                                fades from and to silence (1.5s). fit says
                                whether it stops with its beat (cut), lasts
                                as long as its length or beat (stretch) or
                                plays whole. Music can loop, stop at a key
                                (until) and takes its handover to fade over
                                to the next piece (default 300ms)
  clip set <talk> <id> <field>=<value> [<field>=<value>]... [<id> ...]
                                changes clips: key, track, sound (a sound of
                                the talk, by hash or name), offset, gain,
                                in, out, fadein, fadeout, fit, length, loop,
                                until, handover;
                                all are written at once or none. A voice's
                                id is its stage
  clip put <talk> <id> track=.. key=.. [sound=..] [<field>=<value>]...
                                writes a whole clip, in place of the clip
                                of that id, as a merge conflict prints it;
                                a clip off the pick track needs its sound,
                                a pick takes none: only pin sets it
  clip rm <talk> <id>...        removes clips, and the conflicts a merge
                                left on them (also of a clip already gone);
                                their sounds and audio stay
  pin <talk> <key> <sound>      pins the pick of the sound a beat hits at
                                key (its start, a mark or its end) to any
                                sound of the folder's library (presentor
                                sounds), by name or hash:
                                studio.db keeps a pick row keyed by key that
                                names the library's sound, with no copy of
                                its audio. clip set changes its offset,
                                gain, cut (in, out), fades or muted
  unpin <talk> <key>            leaves the pick to the library again;
                                removes the row when it changes nothing
                                else
  sound prune <talk>            removes the sounds no clip plays and their
                                audio. Sounds only grow on a branch, so a
                                merge never loses one a clip plays; prune
                                on purpose, such as on the main branch;
                                check names what it would remove

Notes of the presenter
  notes <talk> [--json]         what the presenter asks for on the timeline
                                (M in the studio): each note with its
                                number, time, slide and beats, the sound it
                                is about, what the presenter wrote, and the
                                command that draws what is on screen there.
                                An open note waits for an answer; one to
                                check waits for the presenter
  note offer <talk> <note> <sound>... [reply=..]
                                answers a note with sounds of the library
                                (presentor sounds add), by name or hash, the
                                best first. The first plays in place right
                                away, or is added where a sound was missing;
                                the presenter hears it with the slide and
                                keeps it, tries another or sends the note
                                back. What was there before is kept until
                                then
  note done <talk> <note>...    removes notes that are done, such as one
                                answered without a new sound. git keeps them
  note set <talk> <note> <field>=<value>...
                                changes a note: text, reply, state (open or
                                check), key, offset, length, clip
  note put <talk> <note> key=.. [<field>=<value>]...
                                writes a whole note, as a merge conflict
                                prints it

For merges
  resolve <talk> <table> <row key as JSON> [<column>]
                                keeps ours: clears one conflict on a value
                                no command writes, such as a setting of a
                                newer Presentor

A write first brings a studio file of an older Presentor up to date.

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
  presentor studio clip add starlink /time take.mp3 track=narration
  presentor studio clip add starlink TcpSlide/drops drops.wav
  presentor studio clip set starlink TcpSlide/drops offset=-0.2s gain=-3dB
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
    case ("clip", >= 4) when rest.first == "put":
      await command.clipPut(rest[1], rest[2], rest.skip(3).toList());
    case ("clip", >= 3) when rest.first == "rm":
      await command.clipRm(rest[1], rest.skip(2).toList());
    case ("notes", 1 || 2):
      await command.notes(rest);
    case ("note", >= 4) when rest.first == "offer":
      await command.noteOffer(rest[1], rest[2], rest.skip(3).toList());
    case ("note", >= 4) when rest.first == "set" || rest.first == "put":
      await command.noteWrite(
        rest[1],
        rest[2],
        rest.skip(3).toList(),
        whole: rest.first == "put",
      );
    case ("note", >= 3) when rest.first == "done":
      await command.noteDone(rest[1], rest.skip(2).toList());
    case ("pin", 3):
      await command.pin(rest[0], rest[1], rest[2]);
    case ("unpin", 2):
      await command.pin(rest[0], rest[1], null);
    case ("sound", 2) when rest.first == "prune":
      await command.soundPrune(rest[1]);
    case ("resolve", 3 || 4):
      await command.resolve(rest[0], rest[1], rest[2], rest.elementAtOrNull(3));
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

  Future<TalksFolder> _found() async => _folder ?? await TalksFolder.find();

  Future<Talk> _talk(String id) async {
    final folder = await _found();
    return folder.talk(id) ??
        (throw TalksFolderException(
          'Unknown talk "$id"; known: '
          "${folder.talks.map((talk) => talk.id).join(", ")}",
        ));
  }

  /// The conflicts a merge left in the studio file of [talk], each with the
  /// commands that resolve it.
  List<(StudioConflict, ConflictCommands)> _conflicts(Talk talk) => [
    for (final conflict in talk.readStudio((store) => store.conflicts))
      (conflict, conflict.commandsIn(talk.id, p.relative(talk.studioFile))),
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
              conflict.toJsonWith(commands),
          ],
        }),
      );
      return;
    }
    stdout.write(File(p.join(out.path, "report.txt")).readAsStringSync());
    if (conflicts.isEmpty) return;
    stdout.write(
      "\n${[for (final (conflict, _) in conflicts) conflict].reportIn(talk.id, p.relative(talk.studioFile), GitMeeting.of(talk.package.path))}",
    );
  }

  Future<void> set(String id, List<String> words) async {
    final talk = await _talk(id);
    final List<StudioAssignment> cells;
    try {
      cells = parseStudioSet(words);
    } on FormatException catch (error) {
      refuseChange(error);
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
      refuseChange(error);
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
    final (count, clips, broken, sounds, unplayed) = talk.readStudio(
      (store) => (
        store.settings.cells.length,
        store.clips.length,
        store.broken,
        store.layer.sounds.values.toList(),
        store.unplayed,
      ),
    );
    final gone = [
      for (final sound in sounds)
        if (!File(p.join(talk.package.path, sound.file)).existsSync()) sound,
    ];
    final conflicts = _conflicts(talk);
    final out = await _timeline([id]);
    if (out == null) return;
    final json = _json(out);
    final unreached = (json["unreached"]! as Map).cast<String, List>();
    final lost = [
      for (final MapEntry(key: setting, value: keys) in unreached.entries)
        for (final key in keys) "$key:$setting",
    ];
    final silent = (json["unreachedClips"]! as List).cast<Map>();
    final quiet = [...?(json["silentKinds"] as List?)?.cast<String>()];
    final lostPins = [...?(json["unknownPins"] as List?)?.cast<Map>()];
    final empty = [...?(json["emptyPicks"] as List?)?.cast<Map>()];
    if (unplayed.isNotEmpty) {
      stdout
        ..writeln("No clip of $id plays these sounds, kept until a prune:")
        ..writeln(
          [
            for (final sound in unplayed) "  ${sound.name}: ${sound.file}",
          ].join("\n"),
        )
        ..writeln(
          "Remove them and their audio with "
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
        final remove = StudioTable.called(row.table)?.removeWords(id, row.key);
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
                  "${switch (restoreCommand(talk.package.path, sound.file)) {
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
        ),
      );
    }
    exitCode = 1;
  }
}

/// Writes the change [change] works out of what [store] holds
/// ([StudioStore.update]), with the audio it copies into [folder], and says
/// what it wrote, the lines [said] gives of what it did; returns what it
/// did, or null when it wrote nothing.
///
/// A change that cannot be worked out is refused with exit 64 and writes
/// nothing. An edit the file skips, such as a patch of a clip another
/// process removed, is named on stderr after what was written, with
/// exit 1.
AppliedChange? writeStudioChange(
  StudioStore store,
  StudioChange Function(StudioHeld held) change, {
  required Iterable<String> Function(AppliedChange applied) said,
  String? folder,
}) {
  final AppliedChange applied;
  try {
    applied = store.update(change, folder: folder);
  } on FormatException catch (error) {
    refuseChange(error);
    return null;
  }
  said(applied).forEach(stdout.writeln);
  final skipped = applied.skipped.edits;
  if (skipped.isEmpty) return applied;
  stderr.writeln(
    "Skipped ${[for (final edit in skipped) "the ${edit.table.name} row ${edit.key.join(" ")}"].join(", ")}: "
    "the file did not hold what the change was made from.",
  );
  exitCode = 1;
  return applied;
}

/// Says [error] and that nothing was written, and exits with 64.
void refuseChange(FormatException error) {
  stderr.writeln("${error.message}\nNothing was written.");
  exitCode = 64;
}

/// What a change wrote of the clips.
extension WroteClip on AppliedChange {
  /// Whether the change wrote the clip of [id], rather than skip it.
  bool wroteClip(String id) =>
      !skipped.edits.any((edit) => edit.writes(StudioTable.clips, [id]));
}

extension on _StudioCommand {
  /// The studio file of [talk] opened to write, brought up to date first.
  StudioStore _writable(Talk talk) => StudioStore.create(talk.studioFile);

  /// Writes the change [change] works out of what the studio file of
  /// [talk] holds, in the same write transaction ([StudioStore.update]),
  /// with the audio it copies into [folder], and says what it wrote
  /// ([writeStudioChange]). So a clip the studio or another command
  /// changed just before is changed from there, never written over. A
  /// change that cannot be worked out, such as a clip that is not there,
  /// is refused with exit 64.
  void _update(
    Talk talk,
    StudioChange Function(StudioHeld held) change, {
    required Iterable<String> Function(AppliedChange applied) said,
    String? folder,
  }) {
    final store = _writable(talk);
    try {
      writeStudioChange(store, change, said: said, folder: folder);
    } finally {
      store.close();
    }
  }

  String _describe(StudioClip clip) => switch (clip.sound) {
    AutoSound() =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: the library's "
          "pick, ${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
    PinnedSound(:final hash) =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: the library's "
          "sound $hash, ${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
    TalkSound(:final sound) =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: ${sound.name} "
          "from ${clip.fromIn(sound).inMilliseconds}ms to "
          "${clip.toIn(sound).inMilliseconds}ms, "
          "${clip.offset.inMilliseconds}ms after its key, "
          "${clip.show(ClipField.gain)}${_fades(clip)}${clip.muted ? ", muted" : ""}",
  };

  String _fades(StudioClip clip) => [
    if (clip.fadeIn > Duration.zero)
      ", fades in over ${clip.fadeIn.inMilliseconds}ms",
    if (clip.fadeOut > Duration.zero)
      ", fades out over ${clip.fadeOut.inMilliseconds}ms",
    for (final field in [
      ClipField.fit,
      ClipField.length,
      ClipField.loop,
      ClipField.until,
      ClipField.handover,
    ])
      if (clip.values[field] != field.fallback)
        ", ${field.word} ${clip.show(field)}",
  ].join();

  Future<StudioKeys?> _keys(String id) async {
    final out = await _timeline([id]);
    return out == null ? null : StudioKeys.fromTimeline(_json(out));
  }

  Future<void> clipAdd(String id, List<String> words) async {
    final talk = await _talk(id);
    final ClipAddition addition;
    try {
      addition = parseClipAdd(words);
    } on FormatException catch (error) {
      refuseChange(error);
      return;
    }
    final source = File(addition.file);
    if (!source.existsSync()) {
      refuseChange(FormatException("No audio file at ${addition.file}"));
      return;
    }
    talk.upgradeStudio();
    final keys = await _keys(id);
    if (keys == null) return;
    final StudioSound measured;
    final String hash;
    try {
      measured = source.measured(name: p.basenameWithoutExtension(source.path));
      hash = measured.hash;
    } on FormatException catch (error) {
      refuseChange(error);
      return;
    }
    late StudioClip clip;
    StudioClip? replaced;
    _update(
      talk,
      folder: talk.package.path,
      (held) {
        final clips = {for (final clip in held.layer.clips) clip.id: clip};
        final sound = held.sounds[hash] ?? measured;
        final clipId = addition.track.onePerKey
            ? addition.id
            : addition.id ??
                  clipIdFor(
                    p.basenameWithoutExtension(source.path),
                    clips.keys,
                  );
        if (!addition.track.onePerKey && clips.containsKey(clipId)) {
          throw FormatException(
            'The talk has a clip "$clipId" already; give this one its own id=',
          );
        }
        clip = clipOf(addition, sound: sound, id: clipId)
          ..checkAttachment(clips);
        checkClipKey(keys, clip);
        replaced = clips[clip.id];
        return StudioChange(
          [RowEdit.clip(clip.id, clip)],
          audio: {sound.hash: source.path},
        );
      },
      said: (applied) => [
        if (applied.wroteClip(clip.id))
          "${replaced == null ? "Added" : "Replaced"} the ${_describe(clip)}"
              "${switch (replaced?.sound) {
                TalkSound(:final sound) => " (it played ${sound.name})",
                _ => "",
              }}, "
              "audio ${measured.file}.",
      ],
    );
  }

  /// Pins the pick of the sound a beat hits at [key] to the library's sound
  /// [named], one of its kind's group before any other, or unpins it where
  /// [named] is null
  /// ([StudioLayerPins.pinning]). The pin names the library's sound; no
  /// audio is copied into the talk.
  Future<void> pin(String id, String key, String? named) async {
    final talk = await _talk(id);
    final library = await _library();
    final out = await _timeline([id]);
    if (out == null) return;
    final kind = _kindOf(_json(out), key);
    if (kind == null) {
      refuseChange(
        FormatException(
          "No sound of a beat plays at $key; presentor studio show $id "
          "lists the beats with the sounds they hit",
        ),
      );
      return;
    }
    final group = library.groupOf(kind);
    List<StudioSound> called(Iterable<StudioSound> sounds) => [
      for (final sound in sounds)
        if (sound.name == named || sound.hash == named) sound,
    ];
    final found = switch (called(group)) {
      [] => called(library.sounds.values),
      final grouped => [grouped.first],
    };
    if (named != null && found.length != 1) {
      refuseChange(
        FormatException(
          found.isEmpty
              ? "The library has no sound $named; the $kind group has "
                    "${group.isEmpty ? "none" : group.map((sound) => sound.name).join(", ")}"
              : '${found.length} sounds are called "$named"; name one by its '
                    "hash: ${found.map((sound) => sound.hash).join(", ")}",
        ),
      );
      return;
    }
    final sound = named == null ? null : found.single;
    talk.upgradeStudio();
    _update(
      talk,
      folder: talk.package.path,
      (held) => held.layer.withLibrary(library).pinning(key, sound),
      said: (applied) => [
        if (applied.count == 0)
          "$key plays ${sound == null ? "the library's pick" : sound.name} "
              "already; nothing changed."
        else if (sound == null)
          "$key plays the library's pick of $kind again."
        else
          "Pinned $key to ${sound.name} of the library, for its $kind.",
      ],
    );
  }

  /// The folder's sound library, or an empty one where it has none.
  Future<SoundLibrary> _library() async {
    final folder = await _found();
    return StudioStore.exists(folder.libraryFile)
        ? folder.readLibrary((store) => store.library)
        : SoundLibrary.none;
  }

  /// The name of the sound kind a beat hits at [key] in the timeline
  /// [json] ([StudioTimeline.kinds], by the key of its cue): at the cue of
  /// [key] itself, or for a key without its rounds at a round's; or null.
  static String? _kindOf(Map<String, Object?> json, String key) {
    final kinds = (json["kinds"] as Map? ?? const {}).cast<String, Map>();
    final cue = kinds.containsKey(key)
        ? key
        : kinds.keys.where((cue) => ScriptKey.covers(key, cue)).firstOrNull;
    return cue == null ? null : kinds[cue]!["name"] as String?;
  }

  Future<void> clipSet(String id, List<String> words) async {
    final talk = await _talk(id);
    final List<(String, Map<ClipField, String>)> changes;
    try {
      changes = parseClipSet(words);
    } on FormatException catch (error) {
      refuseChange(error);
      return;
    }
    talk.upgradeStudio();
    final moves = changes.any(
      (change) =>
          change.$2.containsKey(ClipField.key) ||
          change.$2.containsKey(ClipField.track) ||
          change.$2.containsKey(ClipField.until),
    );
    final keys = moves ? await _keys(id) : null;
    if (moves && keys == null) return;
    final library = await _library();
    final changed = <String, StudioClip>{};
    final fields = <String, Set<ClipField>>{};
    _update(
      talk,
      (held) {
        changed.clear();
        fields.clear();
        final clips = {for (final clip in held.layer.clips) clip.id: clip};
        final removing = <String>{};
        final renamed = <String, String>{};
        final taken = {...clips.keys};
        for (final (clipId, values) in changes) {
          final before = changed[clipId] ?? clips[clipId];
          if (before == null) {
            throw FormatException(
              'The talk has no clip "$clipId"; its clips are '
              "${clips.isEmpty ? "none" : clips.keys.join(", ")}",
            );
          }
          var clip = before;
          for (final MapEntry(key: field, value: text) in values.entries) {
            clip = clip.withText(field, text, sounds: held.sounds);
          }
          if (clip.id != before.id) {
            removing.add(before.id);
            changed.remove(before.id);
            taken.remove(before.id);
            if (clip.track.onePerKey && taken.contains(clip.id)) {
              throw FormatException(
                "${clip.key} has a voice already, which this would replace; "
                "move or remove it first, such as with "
                "${shellCommand(["presentor", "studio", "clip", "rm", id, clip.id])}",
              );
            }
            if (!clip.track.onePerKey) {
              clip = clip.copyWith(id: clipIdFor(clip.id, taken));
            }
            taken.add(clip.id);
            renamed[before.id] = clip.id;
          }
          changed[clip.id] = clip;
          fields[clip.id] = {...?fields[before.id], ...values.keys};
        }
        final result = {...clips}
          ..removeWhere((id, _) => removing.contains(id))
          ..addAll(changed);
        for (final child in result.values.toList()) {
          if (fields[child.id]?.contains(ClipField.key) ?? false) continue;
          final id = renamed[child.parentId];
          if (id == null) continue;
          final moved = child.copyWith(key: StudioClip.attachedTo(id));
          result[child.id] = moved;
          changed[child.id] = moved;
          (fields[child.id] ??= {}).add(ClipField.key);
        }
        for (final clip in changed.values) {
          clip.checkAttachment(result);
          if (keys != null) checkClipKey(keys, clip);
          held.layer.withLibrary(library).checkPickCut(clip);
        }
        return StudioChange([
          for (final id in removing) RowEdit.clip(id, null),
          for (final clip in changed.values)
            if (clips.containsKey(clip.id) && !removing.contains(clip.id))
              RowEdit.clipFields(clip, fields[clip.id]!)
            else
              RowEdit.clip(clip.id, clip),
        ]);
      },
      said: (applied) {
        final wrote = [
          for (final clip in changed.values)
            if (applied.wroteClip(clip.id)) clip,
        ];
        return [
          for (final clip in wrote)
            "Set ${[for (final field in fields[clip.id]!) "${field.word}=${clip.show(field)}"].join(" ")} "
                "of the ${_describe(clip)}.",
          "Wrote ${wrote.length} clips to ${p.relative(talk.studioFile)}.",
        ];
      },
    );
  }

  Future<void> clipPut(String id, String clipId, List<String> words) async {
    final talk = await _talk(id);
    talk.upgradeStudio();
    final library = await _library();
    late StudioClip clip;
    _update(
      talk,
      (held) {
        clip = parseClipPut(clipId, words, held.sounds, clips: held.layer.clips)
          ..checkAttachment({for (final row in held.layer.clips) row.id: row});
        held.layer.withLibrary(library).checkPickCut(clip);
        return StudioChange([RowEdit.clip(clip.id, clip)]);
      },
      said: (applied) => [
        if (applied.wroteClip(clip.id)) "Wrote the ${_describe(clip)}.",
      ],
    );
  }

  Future<void> clipRm(String id, List<String> ids) async {
    final talk = await _talk(id);
    final (clips, conflicted, broken) = talk.readStudio(
      (store) => (
        {for (final clip in store.clips) clip.id},
        {
          for (final conflict in store.conflicts)
            if (conflict.table == StudioTable.clips.name)
              "${conflict.key.first}",
        },
        {
          for (final row in store.broken)
            if (row.table == StudioTable.clips.name) "${row.key.first}",
        },
      ),
    );
    final unknown = [
      for (final clipId in ids)
        if (!clips.contains(clipId) &&
            !conflicted.contains(clipId) &&
            !broken.contains(clipId))
          clipId,
    ];
    if (unknown.isNotEmpty) {
      refuseChange(
        FormatException(
          "The talk has no clip ${unknown.join(", ")}; its clips are "
          "${clips.isEmpty ? "none" : clips.join(", ")}",
        ),
      );
      return;
    }
    final store = _writable(talk);
    try {
      store.update(
        (held) => StudioChange.removeClips(held.layer.clips, ids.toSet()),
      );
    } finally {
      store.close();
    }
    for (final clipId in ids) {
      stdout.writeln(switch (clipId) {
        _ when clips.contains(clipId) => "Removed the clip $clipId.",
        _ when broken.contains(clipId) =>
          "Removed the clip $clipId, which did not read.",
        _ => "The clip $clipId was gone already; cleared the conflicts on it.",
      });
    }
  }

  StudioNote _note(StudioHeld held, String note) =>
      held.rows.note(note) ??
      (throw FormatException(
        "The talk has no note $note; its notes are "
        "${held.rows.notes.isEmpty ? "none" : held.rows.notes.map((note) => note.id).join(", ")}",
      ));

  Future<void> notes(List<String> arguments) async {
    final id = arguments.first;
    final talk = await _talk(id);
    final rows = talk.readStudio((store) => store.rows);
    final library = await _library();
    final out = await _timeline([id]);
    if (out == null) return;
    final notes = StudioNotes(id, rows, _json(out), library);
    if (arguments.contains("--json")) {
      stdout.writeln(const JsonEncoder.withIndent("  ").convert(notes));
      return;
    }
    stdout.write(notes);
  }

  Future<void> noteOffer(String id, String note, List<String> words) async {
    final talk = await _talk(id);
    final folder = await _found();
    final library = await _library();
    final List<StudioSound> sounds;
    final String? reply;
    try {
      final offer = parseNoteOffer(words);
      sounds = [for (final word in offer.sounds) library.named(word)];
      reply = offer.reply;
    } on FormatException catch (error) {
      refuseChange(error);
      return;
    }
    talk.upgradeStudio();
    _update(
      talk,
      folder: talk.package.path,
      (held) => held.rows.offering(
        _note(held, note),
        sounds,
        library: library,
        audio: (sound) => p.join(folder.libraryFolder, sound.file),
        reply: reply,
      ),
      said: (_) => [
        "Note $note plays ${sounds.first.name} now, for the presenter to "
            "check"
            "${sounds.length == 1 ? "" : "; ${sounds.skip(1).map((sound) => sound.name).join(" and ")} can be tried too"}.",
      ],
    );
  }

  Future<void> noteWrite(
    String id,
    String note,
    List<String> words, {
    required bool whole,
  }) async {
    final talk = await _talk(id);
    talk.upgradeStudio();
    _update(talk, (held) {
      final fields = parseNoteFields(words);
      final row = StudioNote.ofRow({
        if (!whole) ..._note(held, note).toRow(),
        ...fields,
        NoteField.id.columnName: note,
      }).toRow();
      return StudioChange([
        if (whole)
          RowEdit(StudioTable.notes, [note], row)
        else
          RowEdit.patch(
            StudioTable.notes,
            [note],
            {for (final column in fields.keys) column: row[column]},
          ),
      ]);
    }, said: (_) => ["Wrote the note $note."]);
  }

  Future<void> noteDone(String id, List<String> notes) async {
    final talk = await _talk(id);
    talk.upgradeStudio();
    _update(
      talk,
      (held) {
        for (final note in notes) {
          if (!held.rows.holds(StudioTable.notes, [note])) _note(held, note);
        }
        return StudioChange([
          for (final note in notes) RowEdit(StudioTable.notes, [note], null),
        ]);
      },
      said: (applied) => [
        "Done: ${notes.map((note) => "note $note").join(", ")}. "
            "${applied.rows.notes.length} left.",
      ],
    );
  }

  Future<void> soundPrune(String id) async {
    final talk = await _talk(id);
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
      exitCode = 64;
      return;
    }
    final store = _writable(talk);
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

  Future<void> resolve(
    String id,
    String table,
    String key,
    String? column,
  ) async {
    final talk = await _talk(id);
    final List<Object?> row;
    try {
      row = (jsonDecode(key) as List).cast<Object?>();
    } on Object {
      refuseChange(
        FormatException(
          '"$key" is no row key; give it as JSON, such as ["tick"]',
        ),
      );
      return;
    }
    final store = _writable(talk);
    try {
      final applied = store.apply(
        StudioChange(
          [],
          keptConflicts: [(table: table, row: row, column: column)],
        ),
      );
      if (applied.skipped.keptConflicts.isNotEmpty) {
        refuseChange(
          FormatException("No conflict on $table $key ${column ?? ""}"),
        );
        return;
      }
      stdout.writeln("Kept ours of $table $key ${column ?? ""}.");
    } finally {
      store.close();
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

/// The command that brings back the audio [file] of the talk at [folder],
/// relative to it, from the last commit of the checked out branch that
/// held it, such as one removed by a prune on another branch, or null when
/// no commit of it holds the file. It names the file from the root of the
/// repository, so it runs from any folder of it.
String? restoreCommand(String folder, String file) {
  final name = p.posix.joinAll(p.split(file));
  String? git(List<String> arguments) {
    final result = Process.runSync("git", arguments, workingDirectory: folder);
    final out = "${result.stdout}".trim();
    return result.exitCode == 0 && out.isNotEmpty ? out : null;
  }

  final commit = git(["rev-list", "-1", "HEAD", "--", name]);
  if (commit == null) return null;
  for (final source in [commit, "$commit^"]) {
    final held = git([
      ...["ls-tree", "--full-name", "--name-only", source, "--", name],
    ]);
    if (held == null) continue;
    return shellCommand(["git", "checkout", source, "--", ":/$held"]);
  }
  return null;
}
