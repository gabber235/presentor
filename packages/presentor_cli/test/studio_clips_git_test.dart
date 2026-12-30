import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/sounds/sounds_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

const _timeline = <String, Object?>{
  "slides": [
    {
      "slide": 1,
      "id": "Launch",
      "stages": [
        {"key": "Launch/intro", "beats": <Object?>[]},
        {
          "key": "Launch/fall",
          "beats": [
            {"key": "Launch/fall/bounce#1/drop", "marks": <Object?>[]},
          ],
        },
      ],
    },
  ],
  "kinds": {
    "Launch/fall/bounce#1/drop": {"name": "pop", "importance": "normal"},
  },
  "unreached": <String, Object?>{},
  "namedSounds": <Object?>[],
  "unreachedClips": <Object?>[],
};

/// A made up sound of the folder's library called [name], whose hash is
/// made of [audio], its name without one.
StudioSound _pop(String name, {String? audio}) => StudioSound(
  hash: [
    for (final unit in (audio ?? name).codeUnits)
      unit.toRadixString(16).padLeft(2, "0"),
  ].join().padRight(64, "0").substring(0, 64),
  name: name,
  format: "wav",
  length: 300.ms,
);

final _pops = [
  for (final name in ["pop_a", "pop_b", "pop_c"]) _pop(name),
];

/// How the two sides meet: the git operations that run the merge driver.
enum _Meet {
  merge(["merge", "theirs"], GitMeeting.merge),
  rebase(["rebase", "main"], GitMeeting.rebase),
  cherryPick(["cherry-pick", "theirs"], GitMeeting.cherryPick);

  const _Meet(this.arguments, this.meeting);

  /// What runs on the branch it runs on: a rebase runs on theirs, the
  /// others on main.
  final List<String> arguments;

  /// What the conflict report should take it for.
  final GitMeeting meeting;
}

/// A side of a merge: what it changes in the talk's studio file, after
/// writing the audio of the sounds it names into the talk's audio folder.
typedef _Side = ({
  void Function(StudioStore store) studio,
  List<StudioSound> audio,
});

/// The talk's own sound a clip plays.
extension on StudioClip {
  StudioSound get played => switch (sound) {
    TalkSound(:final sound) => sound,
    final other => throw StateError("$id plays no sound of the talk: $other"),
  };
}

void main() {
  late Directory scratch;
  late Map<String, String> installed;
  final tones = <StudioSound, File>{};

  setUpAll(() {
    scratch = Directory.systemTemp.createTempSync("clips_git");
    final built = p.join(scratch.path, "presentor");
    final compiled = Process.runSync(dartExecutable, [
      ...["build", "cli", "-t", "bin/presentor.dart", "-o", built],
    ]);
    if (compiled.exitCode != 0) throw StateError("${compiled.stderr}");
    installed = installPresentor(
      scratch,
      p.join(built, "bundle", "bin", "presentor"),
    );
  });
  tearDownAll(() => scratch.deleteSync(recursive: true));

  /// The sound of a tone of [hertz] for [seconds], made once.
  StudioSound tone(String name, int hertz, {double seconds = 0.4}) {
    final file = File(p.join(scratch.path, "tones", "$name-$hertz.wav"))
      ..parent.createSync(recursive: true);
    if (!file.existsSync()) {
      final made = Process.runSync("ffmpeg", [
        ...["-y", "-loglevel", "error", "-f", "lavfi"],
        ...["-i", "sine=frequency=$hertz:sample_rate=48000:duration=$seconds"],
        file.path,
      ]);
      if (made.exitCode != 0) throw StateError("${made.stderr}");
    }
    final sound = file.measured(name: name);
    tones[sound] = file;
    return sound;
  }

  late Directory root;
  late Talk talk;

  ProcessResult git(List<String> arguments) => Process.runSync(
    "git",
    arguments,
    workingDirectory: root.path,
    environment: installed,
  );

  void make(List<String> arguments) {
    final made = git(arguments);
    if (made.exitCode == 0) return;
    throw StateError("git ${arguments.join(" ")}: ${made.stderr}");
  }

  File audioOf(StudioSound sound) =>
      File(p.join(talk.package.path, sound.file));

  void apply(_Side side) {
    for (final sound in side.audio) {
      final target = audioOf(sound)..parent.createSync(recursive: true);
      tones[sound]!.copySync(target.path);
    }
    final store = StudioStore.create(talk.studioFile);
    try {
      side.studio(store);
    } finally {
      store.close();
    }
  }

  /// Commits [base], then [theirs] on a branch and [ours] on main, meets
  /// them as [meet] does, and returns what git printed. With [clean], the
  /// meeting should need no hand.
  String meet(
    _Meet meet,
    _Side base,
    _Side ours,
    _Side theirs, {
    bool clean = false,
  }) {
    root = Directory(p.join(scratch.path, "repo_${scratch.listSync().length}"))
      ..createSync();
    writeFiles(
      root.path,
      FolderTemplate(
        talk: "intro",
        framework: PathFramework("/src/presentor"),
      ).files,
    );
    talk = TalksFolder.read(root.path).talks.single;
    for (final arguments in [
      ["init", "-q", "-b", "main"],
      ["config", "user.email", "studio@example.com"],
      ["config", "user.name", "studio"],
      for (final MapEntry(:key, :value) in studioGitConfig().entries)
        ["config", key, value],
    ]) {
      make(arguments);
    }
    File(
      p.join(root.path, ".gitattributes"),
    ).writeAsStringSync("$studioAttributes\n$libraryAttributes\n*.wav -text\n");
    apply(base);
    make(["add", "."]);
    make(["commit", "-qm", "base"]);
    make(["checkout", "-qb", "theirs"]);
    apply(theirs);
    make(["add", "-A"]);
    make(["commit", "-qm", "theirs"]);
    make(["checkout", "-q", "main"]);
    apply(ours);
    make(["add", "-A"]);
    make(["commit", "-qm", "ours"]);
    if (meet == _Meet.rebase) make(["checkout", "-q", "theirs"]);
    final met = git(meet.arguments);
    expect(
      met.exitCode == 0,
      clean,
      reason:
          "the ${meet.name} should ${clean ? "run clean" : "stop on a "
                    "conflict"}: ${met.stdout}${met.stderr}",
    );
    return "${met.stdout}${met.stderr}";
  }

  /// The commands the merge printed for [side], `take theirs` or
  /// `keep ours`, in the order of its conflicts.
  List<String> printed(String output, String side) => [
    for (final line in LineSplitter.split(output))
      if (line.trim().startsWith("$side:"))
        line.trim().substring(side.length + 1).trim(),
  ];

  /// Runs `presentor studio` with [words] in this process, with a timeline
  /// of [_timeline], in the repository, and returns its exit code.
  Future<int> studio(List<String> words) async {
    failedWith = 0;
    await IOOverrides.runZoned(
      (() => runStudio(
        words,
        folder: TalksFolder.read(root.path),
        timeline: (_) async =>
            const DeckReport(text: "timeline\n", json: _timeline),
      )).coded,
      getCurrentDirectory: () => root,
    );
    return failedWith;
  }

  /// Runs [command] as printed, each part of an `&&` chain in turn:
  /// `presentor studio ...` in this process, and anything else in a shell
  /// in the repository. Fails the test when a part fails.
  Future<void> run(String command) async {
    final parts = command.split(" && ");
    if (parts.length > 1) {
      for (final part in parts) {
        await run(part);
      }
      return;
    }
    final words = shellWords(command);
    if (words.take(2).join(" ") != "presentor studio") {
      final result = Process.runSync(
        posixShell,
        ["-c", command],
        workingDirectory: root.path,
        environment: installed,
      );
      expect(result.exitCode, 0, reason: "$command: ${result.stderr}");
      return;
    }
    expect(
      await studio(words.skip(2).toList()),
      0,
      reason: "$command should run as printed",
    );
  }

  /// Runs every command the [how] printed for [side], then checks that no
  /// conflict is left in the file and that check passes, runs the closing
  /// step it printed, and checks that the [how] is finished.
  Future<void> resolveAll(_Meet how, String output, String side) async {
    expect(
      output,
      allOf(
        contains("both sides of the ${how.meeting.word}"),
        contains("ours (${how.meeting.ours})"),
        contains("theirs (${how.meeting.theirs})"),
      ),
      reason: "the report should name the ${how.name} and what each side is",
    );
    final commands = printed(output, side);
    expect(commands, isNotEmpty, reason: "the merge should print $side");
    var settled = talk.readStudio((store) => store.rows);
    for (final conflict in settled.conflicts) {
      settled = settled
          .apply(
            side == "take theirs"
                ? conflict.taking(conflict.theirs, rows: settled)
                : conflict.keeping,
          )
          .rows;
    }
    for (final command in commands) {
      expect(
        command,
        isNot(anyOf(contains("sqlite3"), contains("_HEAD"))),
        reason:
            "no printed command should edit the file by hand or name a "
            "commit only one kind of merge has",
      );
      await run(command);
    }
    expect(
      talk.readStudio((store) => [...store.conflicts, ...store.broken]),
      isEmpty,
      reason:
          "running every $side command should resolve every conflict and "
          "leave every row readable",
    );
    expect(
      talk.readStudio((store) => store.rows),
      settled,
      reason: "the printed commands should write what Studio writes for $side",
    );
    expect(
      await studio(["check", "intro"]),
      0,
      reason: "check should pass once every conflict is resolved",
    );
    final closing = [
      for (final line in LineSplitter.split(output))
        if (line.startsWith("Then: ")) line.substring("Then: ".length),
    ];
    expect(
      closing,
      hasLength(1),
      reason: "the report should end with one closing step",
    );
    await run(closing.single);
    final dir = "${git(["rev-parse", "--absolute-git-dir"]).stdout}".trim();
    expect(
      [
        for (final name in [
          "MERGE_HEAD",
          "CHERRY_PICK_HEAD",
          "rebase-merge",
          "rebase-apply",
        ])
          if (FileSystemEntity.typeSync(p.join(dir, name)) !=
              FileSystemEntityType.notFound)
            name,
      ],
      isEmpty,
      reason: "the printed closing step should finish the ${how.name}",
    );
    expect(
      "${git(["status", "--porcelain"]).stdout}",
      isEmpty,
      reason: "nothing should be left uncommitted after the ${how.name}",
    );
  }

  StudioClip tick(StudioSound sound, {double gain = 0, Duration? offset}) =>
      StudioClip(
        id: "tick",
        track: ClipTrack.sound,
        key: "Launch/fall/bounce/drop",
        sound: TalkSound(sound),
        gain: gain,
        offset: offset ?? Duration.zero,
      );

  StudioClip voice(StudioSound sound) => StudioClip(
    track: ClipTrack.voice,
    key: "Launch/intro",
    sound: TalkSound(sound),
  );

  _Side side(
    void Function(StudioStore store) studio, [
    List<StudioSound> audio = const [],
  ]) => (studio: studio, audio: audio);

  final unchanged = side((_) {});

  _Side withTick() {
    final sound = tone("tick", 1000);
    return side(
      (store) => store.apply(
        StudioChange([
          for (final clip in [tick(sound)]) RowEdit.clip(clip.id, clip),
        ]),
      ),
      [sound],
    );
  }

  /// The pick row of the loop's drop pinned to [sound], or left to the
  /// library where it is null, at [gain].
  StudioClip pin(StudioSound? sound, {double gain = 0}) => StudioClip(
    track: ClipTrack.pick,
    key: "Launch/fall/bounce/drop",
    sound: sound == null ? const AutoSound() : PinnedSound(sound.hash),
    gain: gain,
  );

  /// The side that writes the folder's sound library, a pop group of
  /// [_pops], and the pick row [row] when there is one.
  _Side withPops([StudioClip? row]) => side((store) {
    final folder = TalksFolder.read(root.path);
    Directory(folder.libraryFolder).createSync(recursive: true);
    StudioStore.create(folder.libraryFile, schema: StudioSchema.library)
      ..apply(
        StudioChange([
          for (final sound in _pops) ...[
            RowEdit.sound(sound.hash, sound),
            RowEdit.group("pop", sound.hash),
          ],
        ]),
      )
      ..close();
    if (row != null) store.apply(StudioChange([RowEdit.clip(row.id, row)]));
  });

  /// The side that changes the folder's sound library by [edits].
  _Side shelving(List<RowEdit> edits) => side((_) {
    StudioStore.create(
        TalksFolder.read(root.path).libraryFile,
        schema: StudioSchema.library,
      )
      ..apply(StudioChange(edits))
      ..close();
  });

  /// The side that writes the pick row [row].
  _Side picking(StudioClip row) =>
      side((store) => store.apply(StudioChange([RowEdit.clip(row.id, row)])));

  /// Removes the clip [id] as `clip rm` does: its sound and audio stay.
  _Side removing(String id) => side(
    (store) => store.apply(
      StudioChange([
        for (final id in [id]) RowEdit.clip(id, null),
      ]),
    ),
  );

  /// What `presentor studio` with [words] prints to stderr, and its exit
  /// code.
  Future<(int, String)> errorsOf(List<String> words) async {
    final errors = StringBuffer();
    final code = await IOOverrides.runZoned(
      () => studio(words),
      stderr: () => _Buffer(errors),
    );
    return (code, "$errors");
  }

  for (final how in _Meet.values) {
    test("a ${how.name} of two sound libraries leaves nothing to choose", () {
      final [a, b, c] = _pops;
      final byOurs = _pop("called by ours", audio: "shared");
      final byTheirs = _pop("called by theirs", audio: "shared");
      meet(
        how,
        withPops(),
        shelving([
          RowEdit.sound(byOurs.hash, byOurs),
          RowEdit.group("whoosh", byOurs.hash),
          RowEdit.group("pop", a.hash, into: false),
          RowEdit.group("pop", c.hash, into: false),
          RowEdit.group("whoosh", c.hash),
        ]),
        shelving([
          RowEdit.sound(byOurs.hash, byTheirs),
          RowEdit.group("click", byOurs.hash),
          RowEdit.group("pop", b.hash, into: false),
          RowEdit.group("pop", c.hash, into: false),
          RowEdit.group("click", c.hash),
        ]),
        clean: true,
      );
      final (library, conflicts) = StudioStore.read(
        TalksFolder.read(root.path).libraryFile,
        (store) => (store.library, store.conflicts),
        schema: StudioSchema.library,
      );
      expect(
        conflicts,
        isEmpty,
        reason: "a library should never hold a conflict",
      );
      expect(
        library.sounds[byOurs.hash],
        byOurs,
        reason: "audio both sides named should keep the name in use",
      );
      expect(
        library.sounds.keys,
        unorderedEquals([a.hash, b.hash, c.hash, byOurs.hash]),
        reason: "every sound of either side should stay",
      );
      expect(
        {
          for (final MapEntry(key: kind, value: sounds)
              in library.groups.entries)
            kind: {for (final sound in sounds) sound.hash},
        },
        {
          "whoosh": {byOurs.hash, c.hash},
          "click": {byOurs.hash, c.hash},
        },
        reason: "every change of a group on either side should be there",
      );
    });
  }

  test("the same audio added on two branches is one sound, and no "
      "conflict", () {
    final bed = tone("bed", 330);
    meet(
      _Meet.merge,
      unchanged,
      side((store) {
        store.apply(
          StudioChange([
            for (final clip in [
              StudioClip(
                id: "low",
                track: ClipTrack.sound,
                key: "Launch/intro",
                sound: TalkSound(bed),
              ),
            ])
              RowEdit.clip(clip.id, clip),
          ]),
        );
      }, [bed]),
      side((store) {
        store.apply(
          StudioChange([
            for (final clip in [
              StudioClip(
                id: "high",
                track: ClipTrack.sound,
                key: "Launch/fall",
                sound: TalkSound(bed),
              ),
            ])
              RowEdit.clip(clip.id, clip),
          ]),
        );
      }, [bed]),
      clean: true,
    );

    expect(
      talk.readStudio(
        (store) => [
          ...store.sounds.keys,
          ...[for (final clip in store.clips) clip.id]..sort(),
          "conflicts ${store.conflicts.length}",
        ],
      ),
      [bed.hash, "high", "low", "conflicts 0"],
      reason: "the same audio should be one sound on both branches",
    );
  }, timeout: Timeout(3.minutes));

  for (final how in _Meet.values) {
    for (final removed in ["ours", "theirs"]) {
      test("$removed removed the last clip of a sound the other side added a "
          "clip of: a ${how.name} loses no sound", () async {
        final sound = tone("tick", 1000);
        final tock = StudioClip(
          id: "tock",
          track: ClipTrack.sound,
          key: "Launch/intro",
          sound: TalkSound(sound),
        );
        final adding = side(
          (store) => store.apply(StudioChange([RowEdit.clip(tock.id, tock)])),
        );
        removed == "ours"
            ? meet(how, withTick(), removing("tick"), adding, clean: true)
            : meet(how, withTick(), adding, removing("tick"), clean: true);

        expect(
          talk.readStudio(
            (store) => [
              for (final clip in store.clips) clip.id,
              ...store.sounds.keys,
              ...store.broken,
            ],
          ),
          ["tock", sound.hash],
          reason:
              "the added clip should keep its sound, and the removed one go",
        );
        expect(
          audioOf(sound).existsSync(),
          isTrue,
          reason: "the audio should stay, since sounds only grow on a branch",
        );
        expect(
          await studio(["check", "intro"]),
          0,
          reason: "the met file should check clean",
        );
      }, timeout: Timeout(3.minutes));
    }

    test("a sound pruned on one side and played again on the other: a "
        "${how.name} keeps it and check brings its audio back", () async {
      final sound = tone("tick", 1000);
      final tock = StudioClip(
        id: "tock",
        track: ClipTrack.sound,
        key: "Launch/intro",
        sound: TalkSound(sound),
      );
      meet(
        how,
        withTick(),
        side((store) {
          store.apply(StudioChange([RowEdit.clip("tick", null)]));
          for (final pruned in [
            for (final row
                in store.apply(store.pruning).undo.putsInto(StudioTable.sounds))
              StudioSound.ofRow(row),
          ]) {
            audioOf(pruned).deleteSync();
          }
        }),
        side(
          (store) => store.apply(StudioChange([RowEdit.clip(tock.id, tock)])),
        ),
        clean: true,
      );

      expect(
        talk.readStudio(
          (store) => [
            for (final clip in store.clips) clip.id,
            ...store.sounds.keys,
            ...store.broken,
          ],
        ),
        ["tock", sound.hash],
        reason: "a sound a clip plays should stay through the prune",
      );
      final (code, errors) = await errorsOf(["check", "intro"]);
      expect(
        code,
        1,
        reason: "check should fail while the pruned audio is gone: $errors",
      );
      final restore = [
        for (final line in LineSplitter.split(errors))
          if (line.trim().startsWith("bring it back:"))
            line.trim().substring("bring it back:".length).trim(),
      ];
      expect(
        restore,
        hasLength(1),
        reason: "check should print one command that brings the audio back",
      );
      await run(restore.single);
      expect(
        audioOf(sound).sha256Hex,
        sound.hash,
        reason: "the printed command should bring back the audio itself",
      );
      expect(
        await studio(["check", "intro"]),
        0,
        reason: "check should pass once the audio is back",
      );
    }, timeout: Timeout(3.minutes));

    group("every printed command resolves its conflict in a ${how.name}", () {
      for (final pick in ["take theirs", "keep ours"]) {
        test("a setting both sides changed: $pick", () async {
          final output = meet(
            how,
            side(
              (store) => store.apply(
                StudioChange([
                  RowEdit.cell(
                    StudioSetting.hold.on("Launch/intro"),
                    1.seconds,
                  ),
                ]),
              ),
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  RowEdit.cell(
                    StudioSetting.hold.on("Launch/intro"),
                    2.seconds,
                  ),
                ]),
              ),
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  RowEdit.cell(StudioSetting.hold.on("Launch/intro"), null),
                ]),
              ),
            ),
          );

          await resolveAll(how, output, pick);

          expect(
            talk.readStudio(
              (store) => store.settings.valueOf<Duration>(
                StudioSetting.hold,
                "Launch/intro",
              ),
            ),
            pick == "take theirs" ? isNull : 2.seconds,
            reason: "the file should hold the side $pick chose",
          );
        }, timeout: Timeout(3.minutes));

        test("a clip's gain both sides changed: $pick", () async {
          final sound = tone("tick", 1000);
          final output = meet(
            how,
            withTick(),
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [tick(sound, gain: -3)])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [tick(sound, gain: -9)])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
            ),
          );

          await resolveAll(how, output, pick);

          expect(
            talk.readStudio((store) => store.clips.single.gain),
            pick == "take theirs" ? -9.0 : -3.0,
            reason: "the clip should have the gain of the side $pick chose",
          );
        }, timeout: Timeout(3.minutes));

        for (final removed in ["ours", "theirs"]) {
          test("a clip $removed removed and the other side changed: "
              "$pick", () async {
            final sound = tone("tick", 1000);
            final change = side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [tick(sound, gain: -9, offset: -40.ms)])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
            );
            final output = removed == "ours"
                ? meet(how, withTick(), removing("tick"), change)
                : meet(how, withTick(), change, removing("tick"));

            await resolveAll(how, output, pick);

            final kept = (pick == "take theirs") == (removed == "ours");
            expect(
              talk.readStudio(
                (store) => [
                  for (final clip in store.clips)
                    (clip.id, clip.gain, clip.offset, clip.played),
                ],
              ),
              kept ? [("tick", -9.0, -40.ms, sound)] : isEmpty,
              reason: "the clip should be back as changed, or stay removed",
            );
            expect(
              audioOf(sound).existsSync(),
              isTrue,
              reason: "the clip's audio should stay on both sides",
            );
          }, timeout: Timeout(3.minutes));
        }

        for (final (shape, base, ours, theirs) in [
          ("both pin a key", null, pin(_pops[0]), pin(_pops[1], gain: -3)),
          (
            "one pins another sound, one unpins",
            pin(_pops[0], gain: -3),
            pin(_pops[1], gain: -3),
            pin(null, gain: -3),
          ),
        ]) {
          test("two pins of one pick, $shape: $pick", () async {
            final output = meet(
              how,
              withPops(base),
              picking(ours),
              picking(theirs),
            );

            await resolveAll(how, output, pick);

            final chosen = pick == "take theirs" ? theirs : ours;
            expect(
              talk.readStudio(
                (store) => [
                  for (final clip in store.clips) (clip.sound, clip.gain),
                ],
              ),
              [(chosen.sound, chosen.gain)],
              reason: "the pick should hold the side $pick chose",
            );
            failedWith = 0;
            await (() => runSounds(
              ["prune", "--yes"],
              folder: TalksFolder.read(root.path),
              timeline: (_) async => const DeckReport(
                json: {
                  "talks": {"intro": _timeline},
                },
              ),
            )).coded();
            expect(
              failedWith,
              0,
              reason: "prune should run once the pick conflict is resolved",
            );
            failedWith = 0;
          }, timeout: Timeout(3.minutes));
        }

        test("two branches voicing one stage conflict: $pick", () async {
          final (ours, theirs) = (tone("ours", 440), tone("theirs", 660));
          final output = meet(
            how,
            unchanged,
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [voice(ours)]) RowEdit.clip(clip.id, clip),
                ]),
              ),
              [ours],
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [voice(theirs)])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
              [theirs],
            ),
          );

          expect(
            output,
            contains("clips Launch/intro"),
            reason:
                "two voices on one stage should be one conflict on its "
                "voice",
          );
          await resolveAll(how, output, pick);

          final kept = pick == "take theirs" ? theirs : ours;
          expect(
            talk.readStudio(
              (store) => [
                for (final clip in store.clips) (clip.id, clip.played),
              ],
            ),
            [("Launch/intro", kept)],
            reason: "the stage should keep one voice, the one $pick chose",
          );
        }, timeout: Timeout(3.minutes));

        test("a cut past the end of the sound the other side chose: "
            "$pick", () async {
          final (long, short) = (
            tone("long", 1000, seconds: 2),
            tone("short", 700, seconds: 0.5),
          );
          final output = meet(
            how,
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [tick(long)]) RowEdit.clip(clip.id, clip),
                ]),
              ),
              [long],
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [
                    tick(long).copyWith(sound: TalkSound(short)),
                  ])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
              [short],
            ),
            side(
              (store) => store.apply(
                StudioChange([
                  for (final clip in [
                    tick(long).copyWith(cutOut: () => 1500.ms),
                  ])
                    RowEdit.clip(clip.id, clip),
                ]),
              ),
            ),
          );

          expect(
            output,
            contains("clips tick"),
            reason: "a merged clip that cuts past its sound should conflict",
          );
          await resolveAll(how, output, pick);

          expect(
            talk.readStudio(
              (store) => [
                for (final clip in store.clips) (clip.played, clip.cutOut),
              ],
            ),
            [if (pick == "take theirs") (long, 1500.ms) else (short, null)],
            reason: "the clip should be one side's whole clip",
          );
        }, timeout: Timeout(3.minutes));
      }
    });
  }
}

/// A [Stdout] that writes into [buffer].
class _Buffer implements Stdout {
  _Buffer(this.buffer);

  final StringBuffer buffer;

  @override
  void write(Object? object) => buffer.write(object);

  @override
  void writeln([Object? object = ""]) => buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
