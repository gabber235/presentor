import "dart:async";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_check.dart";
import "package:presentor_cli/src/studio/studio_clip_commands.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_cli/src/studio/studio_note_commands.dart";
import "package:presentor_cli/src/studio/studio_setting_commands.dart";
import "package:presentor_cli/src/studio/studio_upkeep_commands.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:sqlite3/sqlite3.dart";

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
sound of deck film. presentor build carries the settings into every app it
makes, and the sound into the macOS, Linux and Windows apps; a web page keeps
the timings and plays no Studio audio.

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

/// `presentor studio`; see [studioUsage]. [folder] and [timeline] stand
/// in for the talks folder found from the working folder and for
/// `presentor deck timeline`, such as in a test.
///
/// A studio file that cannot be read throws a [StudioFileException], which
/// the command line prints as its message.
Future<void> runStudio(
  List<String> arguments, {
  TalksFolder? folder,
  StudioTimelineRun timeline = _deckTimeline,
}) async {
  if (arguments.isEmpty) throw const CommandException.usage(studioUsage);
  if (arguments.askForHelp) {
    stdout.write(studioUsage);
    return;
  }
  final (call, words) = _callOf(arguments);
  await refusing(
    () => call.run(
      () async => StudioFolder(folder ?? await TalksFolder.find(), timeline),
      words,
    ),
  );
}

Future<DeckReport> _deckTimeline(List<String> arguments) {
  final DeckRequest request;
  try {
    request = DeckRequest.parse(["timeline", ...arguments]);
  } on FormatException catch (error) {
    throw CommandException.usage(error.message);
  }
  return deckRun(request);
}

/// The command [arguments] name and the words after its name.
///
/// Throws a [CommandException] that names the word that is wrong or missing
/// when they do not fit it.
(_StudioCall, List<String>) _callOf(List<String> arguments) {
  for (final length in [2, 1]) {
    final name = arguments.take(length).join(" ");
    final call = _calls[name];
    if (call == null) continue;
    final words = arguments.skip(length).toList();
    call.check(name, words);
    return (call, words);
  }
  final first = arguments.first;
  final group = [
    for (final name in _calls.keys)
      if (name.startsWith("$first ")) name,
  ];
  throw CommandException.usage(
    group.isEmpty
        ? 'Unknown studio command "$first"; there are '
              "${_calls.keys.join(", ")}.\n$_seeHelp"
        : "presentor studio $first needs to know what to do: "
              "${group.join(", ")}.\n$_seeHelp",
  );
}

const _seeHelp = "presentor studio help explains each.";

/// How one command of `presentor studio` is called.
class _StudioCall {
  const _StudioCall(
    this.needs,
    this.run, {
    required this.example,
    this.then = "",
    this.most,
  });

  /// What the command cannot do without, in order.
  final List<String> needs;

  /// What may follow [needs].
  final String then;

  /// How many words it takes, or null for any number of them.
  final int? most;

  /// The words of a call that works.
  final String example;

  /// Runs the command; it opens the talks folder only when it needs one.
  final FutureOr<void> Function(
    Future<StudioFolder> Function() open,
    List<String> words,
  )
  run;

  /// Throws a [CommandException] that names what of [words] does not fit.
  void check(String name, List<String> words) {
    final wrong = switch (words.length) {
      final given when given < needs.length => "${needs[given]} is missing",
      final given when given > (most ?? given) =>
        '"${words[most!]}" is one word too many',
      _ => null,
    };
    if (wrong == null) return;
    throw CommandException.usage(
      "presentor studio $name: $wrong.\n\n"
      "  Usage    presentor studio ${[name, ...needs, if (then.isNotEmpty) then].join(" ")}\n"
      "  Example  presentor studio $name $example\n\n"
      "$_seeHelp",
    );
  }
}

final _calls = <String, _StudioCall>{
  "show": _StudioCall(
    ["<talk>"],
    (open, words) async => (await open()).show(words),
    then: "[--json]",
    example: "starlink",
  ),
  "set": _StudioCall(
    ["<talk>", "<key>", "<setting>=<value>"],
    (open, words) async => (await open()).set(words[0], words.sublist(1)),
    then: "[<key>] [<setting>=<value>]...",
    example: "starlink TcpSlide/drops hold=6s",
  ),
  "unset": _StudioCall(
    ["<talk>", "<key>[:<setting>]"],
    (open, words) async => (await open()).unset(words[0], words.sublist(1)),
    then: "...",
    example: "starlink TcpSlide/drops:hold",
  ),
  "check": _StudioCall(
    ["<talk>"],
    (open, words) async => (await open()).check(words.single),
    most: 1,
    example: "starlink",
  ),
  "clip add": _StudioCall(
    ["<talk>", "<key>", "<file>"],
    (open, words) async => (await open()).clipAdd(words[0], words.sublist(1)),
    then: "[<field>=<value>]...",
    example: "starlink TcpSlide/drops drops.wav",
  ),
  "clip set": _StudioCall(
    ["<talk>", "<id>", "<field>=<value>"],
    (open, words) async => (await open()).clipSet(words[0], words.sublist(1)),
    then: "[<id>] [<field>=<value>]...",
    example: "starlink TcpSlide/drops gain=-3dB",
  ),
  "clip put": _StudioCall(
    ["<talk>", "<id>", "track=<track>", "key=<key>"],
    (open, words) async =>
        (await open()).clipPut(words[0], words[1], words.sublist(2)),
    then: "[<field>=<value>]...",
    example: "starlink rain track=sound key=TcpSlide/drops sound=rain",
  ),
  "clip rm": _StudioCall(
    ["<talk>", "<id>"],
    (open, words) async => (await open()).clipRm(words[0], words.sublist(1)),
    then: "[<id>]...",
    example: "starlink TcpSlide/drops",
  ),
  "pin": _StudioCall(
    ["<talk>", "<key>", "<sound>"],
    (open, words) async => (await open()).pin(words[0], words[1], words[2]),
    most: 3,
    example: "starlink TcpSlide/drops/fall drop_001",
  ),
  "unpin": _StudioCall(
    ["<talk>", "<key>"],
    (open, words) async => (await open()).pin(words[0], words[1], null),
    most: 2,
    example: "starlink TcpSlide/drops/fall",
  ),
  "sound prune": _StudioCall(
    ["<talk>"],
    (open, words) async => (await open()).soundPrune(words.single),
    most: 1,
    example: "starlink",
  ),
  "notes": _StudioCall(
    ["<talk>"],
    (open, words) async => (await open()).notes(words),
    then: "[--json]",
    most: 2,
    example: "starlink",
  ),
  "note offer": _StudioCall(
    ["<talk>", "<note>", "<sound>"],
    (open, words) async =>
        (await open()).noteOffer(words[0], words[1], words.sublist(2)),
    then: "[<sound>]... [reply=<text>]",
    example: "starlink 1 drop_001 drop_002",
  ),
  "note done": _StudioCall(
    ["<talk>", "<note>"],
    (open, words) async => (await open()).noteDone(words[0], words.sublist(1)),
    then: "[<note>]...",
    example: "starlink 1",
  ),
  for (final (name, whole, needs) in [
    ("note set", false, ["<field>=<value>"]),
    ("note put", true, ["key=<key>"]),
  ])
    name: _StudioCall(
      ["<talk>", "<note>", ...needs],
      (open, words) async => (await open()).noteWrite(
        words[0],
        words[1],
        words.sublist(2),
        whole: whole,
      ),
      then: "[<field>=<value>]...",
      example: whole
          ? "starlink 1 key=TcpSlide/drops"
          : "starlink 1 state=check",
    ),
  "resolve": _StudioCall(
    ["<talk>", "<table>", "<row key as JSON>"],
    (open, words) async => (await open()).resolve(
      words[0],
      words[1],
      words[2],
      words.elementAtOrNull(3),
    ),
    then: "[<column>]",
    most: 4,
    example: "starlink timing '[\"TcpSlide/drops\"]' hold",
  ),
  "merge": _StudioCall(
    ["<base>", "<ours>", "<theirs>"],
    (_, words) => _merged(
      runStudioMerge(
        words[0],
        words[1],
        words[2],
        words.elementAtOrNull(3) ?? words[1],
      ),
    ),
    then: "[<path>]",
    most: 4,
    example: "base.db ours.db theirs.db",
  ),
  "merge-inner": _StudioCall(
    ["<base>", "<ours>", "<theirs>"],
    (_, words) => _merged(
      runStudioMerge(words[0], words[1], words[2], words[1], inner: true),
    ),
    most: 3,
    example: "base.db ours.db theirs.db",
  ),
  "clean": _StudioCall(
    ["<path>"],
    (_, words) => _clean(words.single),
    most: 1,
    example: "talks/starlink/studio.db",
  ),
  "textconv": _StudioCall(
    ["<path>"],
    (_, words) => stdout.write(studioLines(words.single)),
    most: 1,
    example: "talks/starlink/studio.db",
  ),
};

/// Hands git the exit [code] of a merge.
void _merged(int code) {
  if (code != 0) throw CommandException.reported(code);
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
    throw const CommandException.reported(1);
  }
}
