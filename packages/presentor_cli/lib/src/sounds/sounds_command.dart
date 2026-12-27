import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/sounds/starter.g.dart";
import "package:presentor_cli/src/studio/named_sounds.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The usage of `presentor sounds`.
const soundsUsage = """
presentor sounds <command> [arguments]

The folder's sound library, sounds/library.db at the root of the talks
folder: the sounds a sound kind (SoundKind) picks from, grouped by kind,
each with its loudness, where it is from, its license and its author. Its
audio is in sounds/audio, named by its sha256 and kept in Git LFS, and
sounds/CREDITS.md is written from it on every change. A beat that hits a
kind plays a pick of its group; presentor studio pin fixes the pick of one
beat.

Commands
  add <kind> <file> source=.. license=.. author=.. [name=..]
                                adds the WAV to the group of the kind:
                                copies its audio, measures its loudness
                                over the part that sounds and evens it with
                                the others. name defaults to the file's
                                name. A kind of - puts it in no group: no
                                beat picks it by itself, and a pin or an
                                answer to a note of the presenter
                                (presentor studio note offer) can name it
  list                          every kind with its sounds and their credits
  rm <kind> <sound>             takes a sound, by name or hash, out of the
                                group of the kind. The sound stays in the
                                library until a prune: sounds only grow, so
                                a merge never loses one a talk pinned
  prune [--yes]                 lists the sounds in no group that no talk
                                pins (presentor studio pin), offers for a
                                note or plays from its code, and with --yes
                                removes them and their audio. It plays every
                                talk to know, and refuses while one does not
                                play, or while its studio file holds a merge
                                conflict of its clips or a row it cannot
                                read, either of which may pin a sound
  starter                       adds about 20 CC0 sounds of Kenney
                                (kenney.nl), grouped as whoosh, pop, click,
                                tick, impact and rise

Examples
  presentor sounds starter
  presentor sounds add whoosh swoosh.wav source=https://example.org/swoosh license=CC0-1.0 author=Example
  presentor sounds rm whoosh swoosh
""";

/// What `presentor sounds add` takes for a sound in no group.
const noKind = "-";

/// `presentor sounds`; see [soundsUsage]. [folder] stands in for the talks
/// folder found from the working folder and [timeline] for `presentor deck
/// timeline` of every talk, such as in a test.
Future<void> runSounds(
  List<String> arguments, {
  TalksFolder? folder,
  StudioTimelineRun timeline = deckTimeline,
}) async {
  if (arguments.askForHelp) {
    stdout.write(soundsUsage);
    return;
  }
  final name = arguments.firstOrNull;
  final rest = arguments.skip(1).toList();
  final command = _SoundsCommand(folder ?? TalksFolder.find(), timeline);
  switch ((name, rest.length)) {
    case ("add", >= 2):
      await refusing(
        () => command.add(rest[0], rest[1], rest.skip(2).toList()),
      );
    case ("list", 0):
      command.list();
    case ("rm", 2):
      await refusing(() => command.rm(rest[0], rest[1]));
    case ("prune", 0):
      await command.prune(remove: false);
    case ("prune", 1) when rest.single == "--yes":
      await command.prune(remove: true);
    case ("starter", 0):
      command.starter();
    default:
      stderr.write(soundsUsage);
      throw const CommandException.reported(64);
  }
}

/// The words `sounds add` takes after the file: `source=`, `license=` and
/// `author=`, which every library sound needs, and an optional `name=`.
///
/// Throws a [FormatException] naming what is missing or not known.
({String source, String license, String author, String? name})
parseSoundCredits(List<String> words) {
  const needed = ["source", "license", "author"];
  final given = <String, String>{};
  for (final word in words) {
    final split = word.indexOf("=");
    final key = split < 0 ? word : word.substring(0, split);
    if (split < 0 || !{...needed, "name"}.contains(key)) {
      throw FormatException(
        'Unknown "$word"; give source=, license=, author= and name=',
      );
    }
    given[key] = word.substring(split + 1);
  }
  final missing = [
    for (final key in needed)
      if ((given[key] ?? "").isEmpty) "$key=",
  ];
  if (missing.isNotEmpty) {
    throw FormatException(
      "Every library sound says where it is from, its license and its "
      "author; give ${missing.join(", ")}",
    );
  }
  return (
    source: given["source"]!,
    license: given["license"]!,
    author: given["author"]!,
    name: given["name"],
  );
}

class _SoundsCommand {
  _SoundsCommand(this.folder, this._timeline);

  final TalksFolder folder;
  final StudioTimelineRun _timeline;

  void add(String kind, String path, List<String> words) {
    if (kind != noKind) SoundKind.check(kind);
    final credits = parseSoundCredits(words);
    final file = File(path);
    if (!file.existsSync()) throw FormatException("No audio file at $path");
    final sound = file
        .measuredWav(name: credits.name ?? p.basenameWithoutExtension(path))
        .withCredits(
          source: credits.source,
          license: credits.license,
          author: credits.author,
        );
    _write(
      (held) => StudioChange(
        [
          RowEdit.sound(sound.hash, sound),
          if (kind != noKind) RowEdit.group(kind, sound.hash),
        ],
        audio: {sound.hash: path},
      ),
      said: (_) => [
        "Added ${sound.name} to ${kind == noKind ? "the library" : kind}: ${_level(sound)}, audio "
            "${p.join(SoundLibrary.folder, sound.file)}.",
      ],
    );
  }

  void list() {
    final library = _read();
    if (library.sounds.isEmpty) {
      stdout.writeln(
        "The library has no sounds; add some with presentor sounds add, or "
        "presentor sounds starter.",
      );
      return;
    }
    final kinds = library.groups.keys.toList()..sort();
    for (final kind in kinds) {
      final group = library.groupOf(kind);
      stdout.writeln("$kind (${group.length})");
      for (final sound in group) {
        stdout.writeln("  ${_line(sound)}");
      }
    }
    final grouped = {
      for (final group in library.groups.values)
        for (final sound in group) sound.hash,
    };
    final loose = [
      for (final sound in library.sounds.values)
        if (!grouped.contains(sound.hash)) sound,
    ];
    if (loose.isEmpty) return;
    stdout.writeln("In no group, kept until a prune");
    for (final sound in loose) {
      stdout.writeln("  ${_line(sound)}");
    }
  }

  void rm(String kind, String named) {
    final group = _read().groupOf(kind);
    final sound = group
        .where((sound) => sound.name == named || sound.hash == named)
        .firstOrNull;
    if (sound == null) {
      throw FormatException(
        "The $kind group has no sound $named; it has "
        "${group.isEmpty ? "none" : group.map((sound) => sound.name).join(", ")}",
      );
    }
    _write(
      (held) => StudioChange([RowEdit.group(kind, sound.hash, into: false)]),
      said: (_) => [
        "Took ${sound.name} out of $kind; it stays in the library until "
            "presentor sounds prune.",
      ],
    );
  }

  Future<void> prune({required bool remove}) async {
    if (!StudioStore.exists(folder.libraryFile)) {
      stdout.writeln("The folder has no sound library, so nothing to prune.");
      return;
    }
    final (ungrouped, sounds) = folder.readLibrary(
      (store) => (_unpinned(store.pruning), store.sounds),
    );
    final named = ungrouped.isEmpty
        ? NamedSounds.none
        : NamedSounds.of(
            folder.talks,
            report: (await _timeline(const [])).json,
          );
    final pruning = named.leaveOut(ungrouped, sounds: sounds);
    if (pruning.isEmpty) {
      stdout.writeln(
        "Every sound of the library is in a group, pinned by a talk or "
        "played from its code; none removed.",
      );
      return;
    }
    if (!remove) {
      stdout.writeln(
        describePrune(
          pruning,
          sounds: sounds,
          command: "presentor sounds prune --yes",
        ),
      );
      return;
    }
    final store = _writable();
    final List<StudioSound> pruned;
    try {
      pruned = store.prune(
        (held) => pruning.within(_unpinned(held.pruning)),
        folder: folder.libraryFolder,
      );
      store.writeCredits();
    } finally {
      store.close();
    }
    for (final sound in pruned) {
      stdout.writeln("Removed the sound ${sound.name} (${sound.file}).");
    }
  }

  void starter() {
    final made = Directory.systemTemp.createTempSync("presentor_starter");
    try {
      final edits = <RowEdit>[];
      final audio = <String, String>{};
      final added = <String>[];
      for (final starter in starterSounds) {
        final file = File(p.join(made.path, "${starter.name}.wav"))
          ..writeAsBytesSync(base64.decode(starter.wav));
        final sound = file
            .measuredWav(name: starter.name)
            .withCredits(
              source: starter.source,
              license: starter.license,
              author: starter.author,
            );
        edits.addAll([
          RowEdit.sound(sound.hash, sound),
          RowEdit.group(starter.kind, sound.hash),
        ]);
        audio[sound.hash] = file.path;
        added.add("${starter.kind}: ${starter.name}");
      }
      _write(
        (held) => StudioChange(edits, audio: audio),
        said: (_) => [
          "The library holds the ${starterSounds.length} starter sounds of "
              "Kenney (CC0), credited in "
              "${p.join(SoundLibrary.folder, SoundLibrary.creditsFile)}:",
          for (final line in added) "  $line",
        ],
      );
    } finally {
      made.deleteSync(recursive: true);
    }
  }

  /// Of [pruning], the sounds no talk pins as the talks are now. Refuses
  /// while a talk may pin one it cannot tell of.
  StudioChange _unpinned(StudioChange pruning) {
    final unsure = _unsure();
    if (unsure.isNotEmpty) {
      stderr
        ..writeln(
          "Not pruned: these talks hold clips a pin may be in that cannot be "
          "read yet, so a sound they pin could be lost:",
        )
        ..writeln(unsure.map((line) => "  $line").join("\n"))
        ..writeln(
          "Resolve each conflict (presentor studio check <talk> names how) "
          "or remove the rows that do not read, then prune again.",
        );
      throw const CommandException.reported(64);
    }
    final pinned = _pinned();
    return StudioChange([
      for (final edit in pruning.edits)
        if (!pinned.contains(edit.key.first)) edit,
    ]);
  }

  /// What keeps a prune from knowing every pin, per talk
  /// ([StudioStore.unsettled]).
  List<String> _unsure() => [
    for (final talk in folder.talks)
      if (StudioStore.exists(talk.studioFile))
        for (final line in talk.readStudio((store) => store.unsettled))
          "${talk.id}: $line",
  ];

  /// The hashes of the library sounds the talks of the folder pin or name in
  /// a note, which a prune keeps.
  Set<String> _pinned() => {
    for (final talk in folder.talks)
      if (StudioStore.exists(talk.studioFile))
        for (final clip in talk.readStudio((store) => store.clips))
          if (clip.sound case PinnedSound(:final hash)) hash,
    for (final talk in folder.talks)
      if (StudioStore.exists(talk.studioFile))
        for (final note in talk.readStudio((store) => store.rows.notes))
          ...note.keeps,
  };

  SoundLibrary _read() => StudioStore.exists(folder.libraryFile)
      ? folder.readLibrary((store) => store.library)
      : SoundLibrary.none;

  StudioStore _writable() {
    Directory(folder.libraryFolder).createSync(recursive: true);
    return StudioStore.create(folder.libraryFile, schema: StudioSchema.library);
  }

  void _write(
    StudioChange Function(StudioHeld held) change, {
    required Iterable<String> Function(AppliedChange applied) said,
  }) {
    final store = _writable();
    try {
      writeStudioChange(
        store,
        change,
        said: said,
        folder: folder.libraryFolder,
      );
      store.writeCredits();
    } finally {
      store.close();
    }
  }

  static String _level(StudioSound sound) => switch (sound.loudness) {
    final loudness? =>
      "${loudness.toStringAsFixed(1)} LUFS, played at "
          "${sound.evenedGain >= 0 ? "+" : ""}"
          "${sound.evenedGain.toStringAsFixed(1)} dB",
    null => "no loudness",
  };

  static String _line(StudioSound sound) =>
      "${sound.name}: ${_level(sound)}; ${sound.license ?? "license unknown"} "
      "by ${sound.author ?? "unknown"}, from ${sound.source ?? "unknown"}";
}
