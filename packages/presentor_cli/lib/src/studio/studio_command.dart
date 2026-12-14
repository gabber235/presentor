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
talk's sounds, the audio files in talks/<talk>/audio (kept in Git LFS) with
their measured length and where they sound, and its clips, which place a
sound on a stage or beat. A voice is the one clip of its stage, keyed by
it; a stage with a voice and no hold holds until the voice ends. The open
launcher (presentor run) reads the file and plays a change within a frame;
presentor deck reads it too, and films the voice and sound clips into the
sound of deck film; presentor build carries its settings and the holds of
voices into a built app or web page.

For people and agents
  show <talk> [--json]          every stage, beat and mark with its start,
                                its hold, length or at, whether each comes
                                from the code, the studio or a voice, the
                                clips, and any conflicts a merge left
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

Clips and sounds
  clip add <talk> <key> <file> [track=voice|sound|music] [id=..]
           [offset=..] [gain=..] [in=..] [out=..]
                                copies the audio into talks/<talk>/audio,
                                measures it as a sound (its length, and
                                where it sounds) and places it on a key. A
                                voice (the default track) goes on a stage,
                                keyed by it: a second voice on a stage
                                replaces the first. A sound or music goes
                                on a stage or beat, by its id= (default the
                                file's name); a loop key without #round
                                plays every round. A sound plays only where
                                it sounds; in and out cut it (auto: as its
                                track plays it, never past its end). offset
                                moves it from its key (-40ms, 0.2s), gain in
                                dB (-6dB)
  clip set <talk> <id> <field>=<value> [<field>=<value>]... [<id> ...]
                                changes clips: key, track, sound (a file of
                                the talk's sounds), offset, gain, in, out;
                                all are written at once or none. A voice's
                                id is its stage
  clip put <talk> <id> track=.. key=.. sound=.. [<field>=<value>]...
                                writes a whole clip, in place of the clip
                                of that id, as a merge conflict prints it:
                                of a sound the talk has, or of an audio
                                file in the talk, which it measures
  clip rm <talk> <id>...        removes clips, and the conflicts a merge
                                left on them (also of a clip already gone),
                                then the sounds and audio no clip plays
  sound <talk> <file> [--ours|--theirs]
                                measures the audio file again and writes
                                its sound, which moves every clip of it;
                                with a side, first takes that side's audio
                                from a git merge. A file that is gone
                                removes its sound

For merges
  resolve <talk> <table> <row key as JSON> [<column>]
                                keeps ours: clears one conflict on a table
                                with no command of its own, such as a schema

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
    case ("sound", 2 || 3):
      await command.sound(rest[0], rest[1], rest.elementAtOrNull(2));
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
  List<(StudioConflict, ConflictCommands)> _conflicts(Talk talk) => [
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
              conflictJson(conflict, commands),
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
      (store) => (store.settings.cells.length, store.clips.length),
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
    final silent = (json["unreachedClips"]! as List).cast<Map>();
    if (lost.isEmpty && conflicts.isEmpty && silent.isEmpty) {
      stdout.writeln(
        "ok: every one of the $count studio settings and $clips clips of $id "
        "is reached, and no merge left a conflict.",
      );
      return;
    }
    if (silent.isNotEmpty) {
      stderr
        ..writeln("These clips of $id play with a key no play reaches:")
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

  /// The studio file of [talk] opened to write, brought up to date first.
  StudioStore _writable(Talk talk) => StudioStore.create(talk.studioFile);

  /// Deletes the audio of the sounds in [files] of [talk], which no clip
  /// plays any more, and says so.
  void _dropAudio(Talk talk, List<String> files) {
    for (final file in files) {
      final audio = File(p.join(talk.package.path, file));
      if (!p.isWithin(audioFolder, file) || !audio.existsSync()) continue;
      audio.deleteSync();
      stdout.writeln("Removed the audio $file, which no clip plays.");
    }
  }

  String _describe(StudioClip clip) =>
      "${clip.track.name} clip ${clip.id} on ${clip.key}: ${clip.sound.file} "
      "from ${clip.from.inMilliseconds}ms to ${clip.to.inMilliseconds}ms, "
      "${clip.offset.inMilliseconds}ms after its key, "
      "${ClipField.gain.show(clip)}";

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
      _refuse(error);
      return;
    }
    final source = File(addition.file);
    if (!source.existsSync()) {
      _refuse(FormatException("No audio file at ${addition.file}"));
      return;
    }
    talk.upgradeStudio();
    final keys = await _keys(id);
    if (keys == null) return;
    final folder = talk.package.path;
    final (clips, sounds) = talk.readStudio(
      (store) =>
          ({for (final clip in store.clips) clip.id: clip}, store.sounds),
    );
    final StudioClip clip;
    try {
      final file = audioTargetFor(folder, source.path);
      final sound = measureSound(source, file);
      final clipId = addition.track.onePerKey
          ? addition.id
          : addition.id ?? clipIdFor(sound.name, clips.keys);
      if (!addition.track.onePerKey && clips.containsKey(clipId)) {
        throw FormatException(
          'The talk has a clip "$clipId" already; give this one its own id=',
        );
      }
      clip = clipOf(addition, sound: sound, id: clipId);
      checkClipKey(keys, clip);
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final target = File(p.join(folder, clip.sound.file));
    final copied = !target.existsSync();
    if (copied) {
      target.parent.createSync(recursive: true);
      source.copySync(target.path);
    }
    final replaced = clips[clip.id];
    final store = _writable(talk);
    final List<String> dropped;
    try {
      dropped = store.putClips(
        [clip],
        sounds: [if (!sounds.containsKey(clip.sound.file)) clip.sound],
      );
    } on Object {
      if (copied) target.deleteSync();
      rethrow;
    } finally {
      store.close();
    }
    stdout.writeln(
      "${replaced == null ? "Added" : "Replaced"} the ${_describe(clip)}"
      "${replaced == null ? "" : " (it played ${replaced.sound.file})"}.",
    );
    _dropAudio(talk, dropped);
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
    final (clips, sounds) = talk.readStudio(
      (store) =>
          ({for (final clip in store.clips) clip.id: clip}, store.sounds),
    );
    final changed = <String, StudioClip>{};
    final fields = <String, Set<ClipField>>{};
    final removing = <String>{};
    try {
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
          clip = field.apply(clip, text, sounds: sounds);
        }
        if (clip.id != before.id) {
          removing.add(before.id);
          changed.remove(before.id);
          if (!clip.track.onePerKey && clips.containsKey(clip.id)) {
            clip = clip.copyWith(
              id: clipIdFor(clip.id, {...clips.keys, ...changed.keys}),
            );
          }
        }
        changed[clip.id] = clip;
        fields[clip.id] = {...?fields[before.id], ...values.keys};
      }
      if (fields.values.any(
        (named) =>
            named.contains(ClipField.key) || named.contains(ClipField.track),
      )) {
        final keys = await _keys(id);
        if (keys == null) return;
        for (final clip in changed.values) {
          checkClipKey(keys, clip);
        }
      }
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final store = _writable(talk);
    final List<String> dropped;
    try {
      dropped = store.putClips(
        changed.values,
        removing: removing,
        fields: fields,
      );
    } on FormatException catch (error) {
      _refuse(error);
      return;
    } finally {
      store.close();
    }
    for (final clip in changed.values) {
      stdout.writeln(
        "Set ${[for (final field in fields[clip.id]!) "${field.word}=${field.show(clip)}"].join(" ")} "
        "of the ${_describe(clip)}.",
      );
    }
    stdout.writeln(
      "Wrote ${changed.length} clips to ${p.relative(talk.studioFile)}.",
    );
    _dropAudio(talk, dropped);
  }

  Future<void> clipPut(String id, String clipId, List<String> words) async {
    final talk = await _talk(id);
    talk.upgradeStudio();
    final sounds = talk.readStudio((store) => store.sounds);
    final StudioClip clip;
    try {
      clip = parseClipPut(clipId, words, {
        ...sounds,
        ..._unmeasured(talk, words, sounds),
      });
    } on FormatException catch (error) {
      _refuse(error);
      return;
    }
    final store = _writable(talk);
    final List<String> dropped;
    try {
      dropped = store.putClips(
        [clip],
        sounds: [if (!sounds.containsKey(clip.sound.file)) clip.sound],
      );
    } on FormatException catch (error) {
      _refuse(error);
      return;
    } finally {
      store.close();
    }
    stdout.writeln("Wrote the ${_describe(clip)}.");
    _dropAudio(talk, dropped);
  }

  /// The sound the `sound=` of [words] names, by its file, when the talk's file holds
  /// none of that name but its audio file is in the talk, such as one a
  /// merge took back from git: measured, as `clip add` does.
  Map<String, StudioSound> _unmeasured(
    Talk talk,
    List<String> words,
    Map<String, StudioSound> sounds,
  ) {
    final named = [
      for (final word in words)
        if (word.startsWith("${ClipField.sound.word}="))
          word.substring(ClipField.sound.word.length + 1),
    ].lastOrNull;
    if (named == null || sounds.containsKey(named)) return const {};
    final audio = File(p.join(talk.package.path, named));
    if (!audio.existsSync()) return const {};
    return {named: measureSound(audio, named)};
  }

  Future<void> clipRm(String id, List<String> ids) async {
    final talk = await _talk(id);
    final (clips, conflicted) = talk.readStudio(
      (store) => (
        {for (final clip in store.clips) clip.id},
        {
          for (final conflict in store.conflicts)
            if (conflict.table == StudioStore.clipsTable)
              "${conflict.key.first}",
        },
      ),
    );
    final unknown = [
      for (final clipId in ids)
        if (!clips.contains(clipId) && !conflicted.contains(clipId)) clipId,
    ];
    if (unknown.isNotEmpty) {
      _refuse(
        FormatException(
          "The talk has no clip ${unknown.join(", ")}; its clips are "
          "${clips.isEmpty ? "none" : clips.join(", ")}",
        ),
      );
      return;
    }
    final store = _writable(talk);
    final List<String> dropped;
    try {
      dropped = store.removeClips(ids);
    } finally {
      store.close();
    }
    for (final clipId in ids) {
      stdout.writeln(
        clips.contains(clipId)
            ? "Removed the clip $clipId."
            : "The clip $clipId was gone already; cleared the conflicts on it.",
      );
    }
    _dropAudio(talk, dropped);
  }

  Future<void> sound(String id, String file, String? side) async {
    final talk = await _talk(id);
    if (side != null && side != "--ours" && side != "--theirs") {
      _refuse(FormatException('"$side" is no side; give --ours or --theirs'));
      return;
    }
    final audio = File(p.join(talk.package.path, file));
    if (side != null) {
      final taken = takeSide(audio.path, ours: side == "--ours");
      if (taken != null) stdout.writeln(taken);
    }
    talk.upgradeStudio();
    final store = _writable(talk);
    try {
      if (!audio.existsSync()) {
        store.removeSounds([file]);
        stdout.writeln("Removed the sound $file, whose audio is gone.");
        return;
      }
      final sound = measureSound(audio, file);
      store.putSounds([sound]);
      stdout.writeln(
        "Measured the sound $file: ${sound.length.inMilliseconds}ms, sounds "
        "from ${sound.start.inMilliseconds}ms to ${sound.end.inMilliseconds}ms.",
      );
    } on FormatException catch (error) {
      _refuse(error);
    } finally {
      store.close();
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
      _refuse(
        FormatException(
          '"$key" is no row key; give it as JSON, such as ["tick"]',
        ),
      );
      return;
    }
    final store = _writable(talk);
    try {
      final resolved = store.resolve(
        StudioConflict(
          table: table,
          key: row,
          column: column,
          base: null,
          ours: null,
          theirs: null,
        ),
      );
      if (!resolved) {
        _refuse(FormatException("No conflict on $table $key ${column ?? ""}"));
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
