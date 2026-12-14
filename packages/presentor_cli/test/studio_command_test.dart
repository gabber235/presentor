import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/run_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

final _timeline = <String, Object?>{
  "slides": [
    {
      "slide": 1,
      "id": "Launch",
      "stages": [
        {
          "key": "Launch/intro",
          "beats": [
            {
              "key": "Launch/intro/rise",
              "marks": [
                {"key": "Launch/intro/rise@top"},
              ],
            },
          ],
        },
        {
          "key": "Launch/fall",
          "beats": [
            {"key": "Launch/fall/bounce#1/drop", "marks": <Object?>[]},
            {"key": "Launch/fall/bounce#2/drop", "marks": <Object?>[]},
          ],
        },
      ],
    },
  ],
  "unreached": <String, Object?>{},
};

void main() {
  final keys = StudioKeys.fromTimeline(_timeline);

  test("the key decides what it names", () {
    for (final (key, kind) in [
      ("Launch/intro", StudioKind.stage),
      ("Launch/intro/rise", StudioKind.beat),
      ("Launch/intro/rise@top", StudioKind.mark),
      ("Launch/fall/bounce#2/drop", StudioKind.beat),
      ("Launch/fall/bounce/drop", StudioKind.beat),
    ]) {
      expect(keys.kindOf(key), kind, reason: "$key should name a ${kind.name}");
    }
  });

  test("a setting is checked against the kind its key names", () {
    expect(
      () => keys.check("Launch/intro/rize", StudioSetting.length),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          "message",
          allOf(contains("Launch/intro/rize"), contains("Launch/intro/rise")),
        ),
      ),
      reason: "a misspelled key should be refused with the nearest ones",
    );
    expect(
      () => keys.check("Launch/fall/bounce#3/drop", StudioSetting.length),
      throwsA(isA<FormatException>()),
      reason: "a round no play reaches is unknown too",
    );
    expect(
      () => keys.check("Launch/intro", StudioSetting.length),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          "message",
          allOf(contains("is a stage"), contains("hold")),
        ),
      ),
      reason: "a stage has no length, and the error names what it takes",
    );
  });

  group("the command line names the setting", () {
    test("set takes keys, each with one or more named settings", () {
      expect(
        parseStudioSet([
          "Launch/intro",
          "hold=6s",
          "Launch/intro/rise",
          "length=1.4s",
          "Launch/intro/rise@top",
          "at=500ms",
        ]),
        [
          (key: "Launch/intro", setting: StudioSetting.hold, text: "6s"),
          (
            key: "Launch/intro/rise",
            setting: StudioSetting.length,
            text: "1.4s",
          ),
          (
            key: "Launch/intro/rise@top",
            setting: StudioSetting.at,
            text: "500ms",
          ),
        ],
        reason: "each key should be followed by its named settings",
      );
      for (final (words, problem) in [
        (["Launch/intro", "6s"], "Name the setting"),
        (["Launch/intro"], "Name the setting"),
        (["hold=6s"], "comes before any key"),
        (["Launch/intro", "volume=1"], 'No setting is called "volume"'),
        (<String>[], "at least one key"),
      ]) {
        expect(
          () => parseStudioSet(words),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              "message",
              contains(problem),
            ),
          ),
          reason: "$words should be refused: $problem",
        );
      }
    });

    test("unset takes a key, or a key and its setting", () {
      expect(parseStudioUnset(["Launch/intro", "Launch/intro/rise:length"]), [
        ("Launch/intro", null),
        ("Launch/intro/rise", StudioSetting.length),
      ], reason: "a key alone unsets every setting, key:setting just one");
    });
  });

  group("writes", () {
    late Directory folder;
    late String db;
    setUp(() {
      folder = Directory.systemTemp.createTempSync("studio_command");
      db = p.join(folder.path, StudioStore.file);
    });
    tearDown(() => folder.deleteSync(recursive: true));

    test("set writes every named setting at once", () {
      final written = studioSet(
        db,
        keys,
        parseStudioSet([
          "Launch/intro",
          "hold=6.5s",
          "Launch/intro/rise",
          "length=1400ms",
          "Launch/intro/rise@top",
          "at=0.5s",
          "Launch/fall/bounce/drop",
          "length=300ms",
        ]),
      );

      final expected = Overrides({
        StudioSetting.hold.on("Launch/intro"): 6500.ms,
        StudioSetting.length.on("Launch/intro/rise"): 1400.ms,
        StudioSetting.at.on("Launch/intro/rise@top"): 500.ms,
        StudioSetting.length.on("Launch/fall/bounce/drop"): 300.ms,
      });
      expect(
        Overrides(written),
        expected,
        reason: "set should say each cell it wrote",
      );
      expect(
        StudioStore.read(db, (store) => store.overrides),
        expected,
        reason: "every cell should be written through the store",
      );
    });

    test("set writes nothing when one cell is wrong", () {
      for (final words in [
        ["Launch/intro", "hold=6s", "Launch/intro/rise", "length=soon"],
        ["Launch/intro", "hold=6s", "Launch/intro/rize", "length=1s"],
        ["Launch/intro", "hold=6s", "Launch/intro/rise", "hold=1s"],
      ]) {
        expect(
          () => studioSet(db, keys, parseStudioSet(words)),
          throwsA(isA<FormatException>()),
          reason: "$words holds a value, key or setting that does not fit",
        );
      }
      expect(
        File(db).existsSync(),
        isFalse,
        reason: "a refused set should not even make the file",
      );
    });

    test("set resolves the conflict a merge left on its cell", () {
      studioSet(
        db,
        keys,
        parseStudioSet([
          "Launch/intro",
          "hold=1s",
          "Launch/intro/rise",
          "length=1s",
        ]),
      );
      sqlite3.open(db)
        ..execute(
          "INSERT INTO conflicts VALUES "
          "('Launch/intro', 'hold', 500, 1000, 2000), "
          "('Launch/intro/rise', 'length', 500, 1000, 2000)",
        )
        ..close();

      studioSet(db, keys, parseStudioSet(["Launch/intro", "hold=2s"]));

      expect(
        StudioStore.read(
          db,
          (store) => store.conflicts.map((conflict) => conflict.key).toList(),
        ),
        ["Launch/intro/rise"],
        reason: "only the cell that was set should be resolved",
      );
    });

    test("unset removes keys or named cells at once", () {
      studioSet(
        db,
        keys,
        parseStudioSet([
          "Launch/intro",
          "hold=1s",
          "Launch/fall/bounce/drop",
          "length=300ms",
          "Launch/intro/rise",
          "length=1s",
        ]),
      );
      expect(
        studioUnset(
          db,
          parseStudioUnset([
            "Launch/intro",
            "Launch/fall/bounce/drop:length",
            "Launch/intro/rise:hold",
          ]),
        ),
        2,
        reason: "unset should say how many settings it removed",
      );
      expect(
        studioUnset(db, parseStudioUnset(["Launch/intro"])),
        0,
        reason: "a second unset finds nothing",
      );
      expect(
        StudioStore.read(db, (store) => store.overrides),
        Overrides({StudioSetting.length.on("Launch/intro/rise"): 1.seconds}),
        reason: "only the cells named should be removed",
      );
    });

    test("unset of a talk without a studio file makes none", () {
      expect(
        studioUnset(db, parseStudioUnset(["Launch/intro"])),
        0,
        reason: "there is nothing to remove",
      );
      expect(File(db).existsSync(), isFalse, reason: "no file should appear");
    });
  });

  group("presentor studio on a talk's file", () {
    late Directory root;
    late TalksFolder folder;
    late Talk talk;
    final timelines = <int>[];

    setUp(() {
      root = Directory.systemTemp.createTempSync("studio_cli");
      writeFiles(
        root.path,
        FolderTemplate(
          talk: "intro",
          framework: PathFramework("/src/presentor"),
        ).files,
      );
      folder = TalksFolder.read(root.path);
      talk = folder.talks.single;
      timelines.clear();
      exitCode = 0;
    });
    tearDown(() {
      exitCode = 0;
      root.deleteSync(recursive: true);
    });

    /// `presentor studio` in [folder], whose deck timeline gives
    /// [_timeline] after checking that the studio file reads.
    Future<void> studio(List<String> arguments) => runStudio(
      arguments,
      folder: folder,
      timeline: (arguments) async {
        timelines.add(talk.readStudio((store) => store.overrides.cells.length));
        final out = Directory(p.join(root.path, "timeline"))
          ..createSync(recursive: true);
        File(
          p.join(out.path, "report.json"),
        ).writeAsStringSync(jsonEncode(_timeline));
        File(p.join(out.path, "report.txt")).writeAsStringSync("timeline\n");
        return out;
      },
    );

    /// A sine tone that lasts [length] after [silence], made by ffmpeg
    /// outside the talk.
    String tone(String name, Duration length, {Duration? silence}) {
      final file = p.join(root.path, name);
      final result = Process.runSync("ffmpeg", [
        ...["-y", "-loglevel", "error", "-f", "lavfi"],
        "-i",
        "sine=frequency=440:sample_rate=48000:"
            "duration=${length.inMicroseconds / 1000000}",
        if (silence != null) ...[
          "-af",
          "adelay=${silence.inMilliseconds}:all=1",
        ],
        file,
      ]);
      if (result.exitCode != 0) throw StateError("${result.stderr}");
      return file;
    }

    List<StudioClip> clips() => talk.readStudio((store) => store.clips);

    test(
      "clip add copies the file into the talk and measures its length",
      () async {
        final voice = tone("intro.wav", 600.ms);
        final tick = tone("tick.wav", 100.ms, silence: 200.ms);

        await studio([
          "clip",
          "add",
          "intro",
          "Launch/intro",
          voice,
          "offset=200ms",
        ]);
        await studio([
          ...["clip", "add", "intro", "Launch/fall/bounce/drop", tick],
          "track=sound",
        ]);

        expect(exitCode, 0, reason: "both clips should be added");
        final copy = File(p.join(talk.package.path, "audio", "intro.wav"));
        expect(
          copy.readAsBytesSync(),
          File(voice).readAsBytesSync(),
          reason: "the audio should be copied into the talk's audio folder",
        );
        final [added, sound] = clips();
        expect(
          (added.id, added.track, added.file, added.offset),
          ("intro", ClipTrack.voice, "audio/intro.wav", 200.ms),
          reason: "a clip should be named after its file, on the voice track",
        );
        expect(
          (added.length - 600.ms).inMilliseconds.abs(),
          lessThanOrEqualTo(5),
          reason: "the length should be measured from the audio",
        );
        expect(
          (sound.trimIn - 200.ms).inMilliseconds.abs(),
          lessThanOrEqualTo(10),
          reason: "a sound should be trimmed where it is silent at its start",
        );
      },
    );

    test("studio clip add set and rm", () async {
      final voice = tone("intro.wav", 600.ms);
      final tick = tone("tick.wav", 100.ms);

      await studio(["clip", "add", "intro", "Launch/intro/rize", voice]);
      expect(exitCode, 64, reason: "an unknown key should be refused");
      expect(
        Directory(p.join(talk.package.path, "audio")).existsSync(),
        isFalse,
        reason: "a refused clip should copy nothing",
      );
      exitCode = 0;
      await studio(["clip", "add", "intro", "Launch/intro/rise", voice]);
      expect(
        exitCode,
        64,
        reason: "a voice clip belongs to a stage, never a beat",
      );
      exitCode = 0;

      await studio(["clip", "add", "intro", "Launch/intro", voice]);
      await studio([
        "clip",
        "add",
        "intro",
        "Launch/fall",
        tick,
        "track=sound",
      ]);
      await studio([
        ...["clip", "set", "intro", "intro", "gain=-6dB", "offset=-0.1s"],
        ...["tick", "key=Launch/fall/bounce/drop", "in=10ms"],
      ]);
      expect(exitCode, 0, reason: "a batch of valid changes should be set");
      expect(
        [
          for (final clip in clips())
            (clip.id, clip.key, clip.gain, clip.offset, clip.trimIn),
        ],
        [
          ("intro", "Launch/intro", -6.0, -100.ms, Duration.zero),
          ("tick", "Launch/fall/bounce/drop", 0.0, Duration.zero, 10.ms),
        ],
        reason: "each clip should take the values named for it",
      );

      final before = clips();
      for (final words in [
        ["intro", "gain=-1dB", "tick", "gain=loud"],
        ["intro", "gain=-1dB", "tick", "key=Launch/nowhere"],
        ["intro", "gain=-1dB", "nosuch", "gain=-2dB"],
      ]) {
        await studio(["clip", "set", "intro", ...words]);
        expect(exitCode, 64, reason: "${words.last} should be refused");
        expect(
          clips(),
          before,
          reason: "a refused batch should write none of its clips",
        );
        exitCode = 0;
      }

      await studio(["clip", "rm", "intro", "intro", "nosuch"]);
      expect(exitCode, 64, reason: "an unknown clip should be refused");
      expect(clips(), before, reason: "a refused rm should remove nothing");
      exitCode = 0;
      await studio(["clip", "rm", "intro", "intro"]);
      expect(
        [for (final clip in clips()) clip.id],
        ["tick"],
        reason: "rm should remove the clip",
      );
      expect(
        File(p.join(talk.package.path, "audio", "intro.wav")).existsSync(),
        isFalse,
        reason: "audio no clip plays any more should leave the talk",
      );
    });

    test("check reports clips on keys no play reaches", () async {
      StudioStore.create(talk.studioFile)
        ..putClips([
          StudioClip(
            id: "lost",
            track: ClipTrack.sound,
            file: "audio/lost.wav",
            key: "Launch/outro",
            length: 100.ms,
          ),
          StudioClip(
            id: "beat",
            track: ClipTrack.voice,
            file: "audio/beat.wav",
            key: "Launch/intro/rise",
            length: 100.ms,
          ),
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            file: "audio/tick.wav",
            key: "Launch/fall/bounce/drop",
            length: 100.ms,
          ),
        ])
        ..close();
      final errors = <String>[];

      await IOOverrides.runZoned(
        () => studio(["check", "intro"]),
        stderr: () => _Lines(errors),
      );

      expect(exitCode, 1, reason: "clips no play reaches should fail check");
      expect(
        errors.join(),
        allOf(
          contains("lost"),
          contains("beat"),
          isNot(contains("tick ")),
          contains("presentor studio clip rm intro beat lost"),
        ),
        reason: "check should name each clip no play reaches and its fix",
      );
    });

    void olderFile(Map<String, int> holds) {
      final db = sqlite3.open(talk.studioFile)
        ..execute(StudioStore.migrations[1].join(";\n"));
      for (final MapEntry(:key, :value) in holds.entries) {
        db.execute("INSERT INTO settings VALUES (?, 'hold', ?)", [key, value]);
      }
      db
        ..userVersion = 1
        ..close();
    }

    int schemaOf(String path) {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        return db.userVersion;
      } finally {
        db.close();
      }
    }

    test("set brings an older file up to date before the timeline", () async {
      olderFile({"Launch/fall": 2000});

      await studio(["set", "intro", "Launch/intro", "hold=6s"]);

      expect(exitCode, 0, reason: "set on an older file should work");
      expect(timelines, [
        1,
      ], reason: "the timeline should read the upgraded file, with its row");
      expect(
        schemaOf(talk.studioFile),
        StudioStore.schemaVersion,
        reason: "the file should be at this Presentor's schema",
      );
      expect(
        talk.readStudio((store) => store.overrides),
        Overrides({
          StudioSetting.hold.on("Launch/fall"): 2.seconds,
          StudioSetting.hold.on("Launch/intro"): 6.seconds,
        }),
        reason: "the older row and the new one should both be there",
      );
    });

    test("unset brings an older file up to date", () async {
      olderFile({"Launch/fall": 2000, "Launch/intro": 1000});

      await studio(["unset", "intro", "Launch/fall:hold"]);

      expect(
        schemaOf(talk.studioFile),
        StudioStore.schemaVersion,
        reason: "the file should be at this Presentor's schema",
      );
      expect(
        talk.readStudio((store) => store.overrides),
        Overrides({StudioSetting.hold.on("Launch/intro"): 1.seconds}),
        reason: "unset should remove the named cell of the upgraded file",
      );
    });

    test("a reader of an older file names the command that works", () {
      olderFile({"Launch/fall": 2000});
      for (final command in [
        ["show", "intro"],
        ["check", "intro"],
      ]) {
        expect(
          () => studio(command),
          throwsA(
            isA<StudioFileException>().having(
              (error) => error.message,
              "message",
              contains("presentor studio set"),
            ),
          ),
          reason: "${command.first} should not read an older file",
        );
      }
    });

    test("an unreadable file stops every command with its fix", () async {
      StudioStore.create(talk.studioFile)
        ..write({StudioSetting.hold.on("Launch/intro"): 1.seconds})
        ..close();
      damageStudioFile(talk.studioFile);
      final fix = "git checkout -- ${talk.studioFile}";

      for (final command in [
        ["show", "intro"],
        ["check", "intro"],
        ["set", "intro", "Launch/intro", "hold=6s"],
        ["unset", "intro", "Launch/intro"],
      ]) {
        await expectLater(
          studio(command),
          throwsA(
            isA<StudioFileException>().having(
              (error) => error.message,
              "message",
              contains(fix),
            ),
          ),
          reason:
              "${command.first} of a damaged file should say how to "
              "restore it",
        );
      }
      expect(
        () => studioDefines(folder.talks, p.join(root.path, "build")),
        throwsA(isA<StudioFileException>()),
        reason: "run and build should refuse a damaged file the same way",
      );
      expect(timelines, isEmpty, reason: "nothing should play a damaged file");
    });

    test("the command line prints the fix and exits non zero", () async {
      StudioStore.create(talk.studioFile)
        ..write({StudioSetting.hold.on("Launch/intro"): 1.seconds})
        ..close();
      damageStudioFile(talk.studioFile);
      final cli = p.join(Directory.current.path, "bin", "presentor.dart");

      final result = await Process.run(Platform.resolvedExecutable, [
        "run",
        cli,
        "studio",
        "show",
        "intro",
      ], workingDirectory: root.path);

      expect(result.exitCode, 1, reason: "a damaged file is a failure");
      expect(
        result.stderr,
        allOf(
          contains("is damaged"),
          contains("git checkout -- "),
          isNot(contains("Unhandled exception")),
        ),
        reason: "the message should say how to restore it, without a trace",
      );
    }, timeout: Timeout(2.minutes));
  });

  test("reading a talk's studio file never writes it", () {
    final folder = Directory.systemTemp.createTempSync("studio_read");
    addTearDown(() => folder.deleteSync(recursive: true));
    final talk = Talk(WorkspacePackage("talk", folder.path), "deck");
    final db = File(talk.studioFile)..writeAsBytesSync(const []);

    expect(
      talk.readStudio((store) => store.overrides),
      Overrides.none,
      reason: "an empty file, such as one git just made, has no settings yet",
    );
    expect(
      db.lengthSync(),
      0,
      reason:
          "doctor, generate and deck should never write a schema into a "
          "file git may still be writing",
    );
  });

  test("a build carries every talk's studio settings as a define", () {
    final folder = Directory.systemTemp.createTempSync("studio_build");
    addTearDown(() => folder.deleteSync(recursive: true));
    final intro = Talk(
      WorkspacePackage("intro", p.join(folder.path, "intro")),
      "deck",
    );
    final outro = Talk(
      WorkspacePackage("outro", p.join(folder.path, "outro")),
      "deck",
    );
    Directory(intro.package.path).createSync();
    Directory(outro.package.path).createSync();
    StudioStore.create(intro.studioFile)
      ..write({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.at.on("Launch/intro/rise@top"): 500.ms,
      })
      ..close();
    final build = p.join(folder.path, "build");

    final flags = studioDefines([intro, outro], build);

    expect(flags, [
      "--dart-define-from-file=${p.join(build, studioDefinesFile)}",
    ], reason: "the settings should reach the build as one define file");
    final defines =
        jsonDecode(File(p.join(build, studioDefinesFile)).readAsStringSync())
            as Map<String, Object?>;
    expect(jsonDecode(defines["PRESENTOR_STUDIO"]! as String), {
      "intro": {
        "Launch/intro": {"hold": 6000},
        "Launch/intro/rise@top": {"at": 500},
      },
    }, reason: "each talk with settings should carry them by key and setting");
  });

  test("derived holds reach builds through the define file", () {
    final folder = Directory.systemTemp.createTempSync("studio_voice_build");
    addTearDown(() => folder.deleteSync(recursive: true));
    final intro = Talk(
      WorkspacePackage("intro", p.join(folder.path, "intro")),
      "deck",
    );
    Directory(intro.package.path).createSync();
    StudioStore.create(intro.studioFile)
      ..putClips([
        StudioClip(
          id: "intro",
          track: ClipTrack.voice,
          file: "audio/intro.wav",
          key: "Launch/intro",
          length: 4200.ms,
          offset: 300.ms,
        ),
      ])
      ..close();
    final build = p.join(folder.path, "build");

    studioDefines([intro], build);

    final defines =
        jsonDecode(File(p.join(build, studioDefinesFile)).readAsStringSync())
            as Map<String, Object?>;
    expect(
      jsonDecode(defines["PRESENTOR_STUDIO"]! as String),
      {
        "intro": {
          "Launch/intro": {"hold": 4500},
        },
      },
      reason:
          "a build has no audio, so the hold the voice clip gives should "
          "travel as a hold",
    );
  });
}

/// A standard error that keeps what is written to it.
class _Lines implements Stdout {
  _Lines(this.lines);

  final List<String> lines;

  @override
  void write(Object? object) => lines.add("$object");

  @override
  void writeln([Object? object = ""]) => lines.add("$object\n");

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
