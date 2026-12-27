import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/run_command.dart";
import "package:presentor_cli/src/studio/studio_cells.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

const _timeline = <String, Object?>{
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
  "unreachedClips": <Object?>[],
  "namedSounds": <Object?>[],
};

/// The talk's own sound a clip plays, and where in it the clip starts.
extension on StudioClip {
  StudioSound get played => switch (sound) {
    TalkSound(:final sound) => sound,
    final other => throw StateError("$id plays no sound of the talk: $other"),
  };

  Duration get from => fromIn(played);
}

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
      final raw = sqlite3.open(db);
      for (final (key, setting) in [
        ("Launch/intro", "hold"),
        ("Launch/intro/rise", "length"),
      ]) {
        StudioStore.putConflict(
          raw,
          StudioConflict(
            table: "settings",
            key: [key, setting],
            column: "value",
            base: 500,
            ours: 1000,
            theirs: 2000,
          ),
        );
      }
      raw.close();

      studioSet(db, keys, parseStudioSet(["Launch/intro", "hold=2s"]));

      expect(
        StudioStore.read(
          db,
          (store) => [
            for (final conflict in store.conflicts) conflict.key.first,
          ],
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
      failedWith = 0;
    });
    tearDown(() {
      failedWith = 0;
      root.deleteSync(recursive: true);
    });

    /// `presentor studio` in [folder], whose deck timeline gives
    /// [timeline] after checking that the studio file reads.
    Future<void> studio(
      List<String> arguments, {
      Map<String, Object?> timeline = _timeline,
    }) => (() => runStudio(
      arguments,
      folder: folder,
      timeline: (arguments) async {
        timelines.add(talk.readStudio((store) => store.overrides.cells.length));
        return DeckReport(text: "timeline\n", json: timeline);
      },
    )).coded();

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

    File audioOf(StudioSound sound) =>
        File(p.join(talk.package.path, sound.file));

    /// What [arguments] print to stderr, run with `presentor studio`.
    Future<String> errorsOf(List<String> arguments) async {
      final errors = <String>[];
      await IOOverrides.runZoned(
        () => studio(arguments),
        stderr: () => _Lines(errors),
      );
      return errors.join();
    }

    /// What [arguments] print to stdout, run with `presentor studio`.
    Future<String> outputOf(
      List<String> arguments, {
      Map<String, Object?> timeline = _timeline,
    }) async {
      final out = <String>[];
      await IOOverrides.runZoned(
        () => studio(arguments, timeline: timeline),
        stdout: () => _Lines(out),
      );
      return out.join();
    }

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

        expect(failedWith, 0, reason: "both clips should be added");
        final [added, sound] = clips();
        final hash = File(voice).sha256Hex;
        expect(
          (added.played.file, added.played.name),
          ("audio/$hash.wav", "intro"),
          reason: "the audio should be named by its sha256, its name kept",
        );
        expect(
          audioOf(added.played).readAsBytesSync(),
          File(voice).readAsBytesSync(),
          reason: "the audio should be copied into the talk's audio folder",
        );
        expect(
          (added.id, added.track, added.offset),
          ("Launch/intro", ClipTrack.voice, 200.ms),
          reason: "a voice should be keyed by its stage, on the voice track",
        );
        expect(
          (added.played.length - 600.ms).inMilliseconds.abs(),
          lessThanOrEqualTo(5),
          reason: "the length should be measured from the audio",
        );
        expect(
          sound.id,
          "tick",
          reason: "a sound should be named after its file",
        );
        expect(
          (sound.from - 200.ms).inMilliseconds.abs(),
          lessThanOrEqualTo(10),
          reason: "a sound should be trimmed where it is silent at its start",
        );
        expect(
          (added.played, sound.played),
          (
            File(voice).measuredWav(name: "intro"),
            File(tick).measuredWav(name: "tick"),
          ),
          reason:
              "a WAV should be measured as the studio measures a take, with "
              "one silence rule",
        );
      },
    );

    test("studio clip add set and rm", () async {
      final voice = tone("intro.wav", 600.ms);
      final tick = tone("tick.wav", 100.ms);

      await studio(["clip", "add", "intro", "Launch/intro/rize", voice]);
      expect(failedWith, 64, reason: "an unknown key should be refused");
      expect(
        Directory(p.join(talk.package.path, "audio")).existsSync(),
        isFalse,
        reason: "a refused clip should copy nothing",
      );
      failedWith = 0;
      await studio(["clip", "add", "intro", "Launch/intro/rise", voice]);
      expect(
        failedWith,
        64,
        reason: "a voice clip belongs to a stage, never a beat",
      );
      failedWith = 0;
      await studio(["clip", "add", "intro", "Launch/intro", voice, "id=take"]);
      expect(failedWith, 64, reason: "a voice takes its stage as its id");
      failedWith = 0;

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
        ...["clip", "set", "intro", "Launch/intro", "gain=-6dB"],
        ...["offset=-0.1s"],
        ...["tick", "key=Launch/fall/bounce/drop", "in=10ms"],
        ...["fadein=5ms", "fadeout=0.02s"],
      ]);
      expect(failedWith, 0, reason: "a batch of valid changes should be set");
      expect(
        [
          for (final clip in clips())
            (clip.id, clip.key, clip.gain, clip.offset, clip.cutIn),
        ],
        [
          ("Launch/intro", "Launch/intro", -6.0, -100.ms, null),
          ("tick", "Launch/fall/bounce/drop", 0.0, Duration.zero, 10.ms),
        ],
        reason: "each clip should take the values named for it",
      );
      expect(
        [for (final clip in clips()) (clip.fadeIn, clip.fadeOut)],
        [(Duration.zero, Duration.zero), (5.ms, 20.ms)],
        reason: "a clip should fade only where it was told to",
      );

      final before = clips();
      for (final words in [
        ["Launch/intro", "gain=-1dB", "tick", "gain=loud"],
        ["Launch/intro", "gain=-1dB", "tick", "key=Launch/nowhere"],
        ["Launch/intro", "gain=-1dB", "nosuch", "gain=-2dB"],
        ["Launch/intro", "gain=-1dB", "tick", "sound=nosuch"],
        ["Launch/intro", "gain=-1dB", "tick", "fit=sideways"],
      ]) {
        await studio(["clip", "set", "intro", ...words]);
        expect(failedWith, 64, reason: "${words.last} should be refused");
        expect(
          clips(),
          before,
          reason: "a refused batch should write none of its clips",
        );
        failedWith = 0;
      }

      await studio(["clip", "rm", "intro", "Launch/intro", "nosuch"]);
      expect(failedWith, 64, reason: "an unknown clip should be refused");
      expect(clips(), before, reason: "a refused rm should remove nothing");
      failedWith = 0;

      await studio([
        ...["clip", "set", "intro", "tick", "track=music", "loop=yes"],
        ...["until=Launch/nowhere"],
      ]);
      expect(failedWith, 64, reason: "music cannot stop where nothing plays");
      failedWith = 0;
      await studio([
        ...["clip", "set", "intro", "tick", "track=music", "loop=yes"],
        ...["until=Launch/fall", "handover=2s"],
      ]);
      final music = clips().singleWhere((clip) => clip.id == "tick");
      expect(
        (music.loop, music.until, music.handover),
        (true, "Launch/fall", 2.seconds),
        reason: "music should loop until its key and fade over in its time",
      );

      final [introVoice, tickSound] = [for (final clip in before) clip.played];
      await studio(["clip", "rm", "intro", "Launch/intro"]);
      expect(
        [for (final clip in clips()) clip.id],
        ["tick"],
        reason: "rm should remove the clip",
      );
      expect(
        audioOf(introVoice).existsSync(),
        isTrue,
        reason: "audio no clip plays any more should stay until a prune",
      );
      expect(talk.readStudio((store) => store.sounds.keys.toSet()), {
        introVoice.hash,
        tickSound.hash,
      }, reason: "the sound no clip plays should stay: sounds only grow");
    });

    test("check names unplayed sounds and sound prune removes them", () async {
      final voice = tone("intro.wav", 600.ms);
      final tick = tone("tick.wav", 100.ms);
      await studio(["clip", "add", "intro", "Launch/intro", voice]);
      await studio([
        ...["clip", "add", "intro", "Launch/fall", tick, "track=sound"],
      ]);
      final [introVoice, tickSound] = [for (final clip in clips()) clip.played];
      await studio(["clip", "rm", "intro", "Launch/intro"]);

      final checked = await outputOf(["check", "intro"]);

      expect(failedWith, 0, reason: "an unplayed sound is a note, no failure");
      expect(
        checked,
        allOf(
          contains("intro: ${introVoice.file}"),
          contains("presentor studio sound prune intro"),
        ),
        reason: "check should name the unplayed sound and the prune command",
      );

      final listed = await outputOf(["sound", "prune", "intro"]);
      expect(
        listed,
        allOf(
          contains("intro: ${introVoice.file}"),
          contains("presentor studio sound prune intro --yes"),
        ),
        reason: "a prune should first say what would go and how to do it",
      );
      expect(
        audioOf(introVoice).existsSync(),
        isTrue,
        reason: "listing should remove nothing",
      );

      final pruned = await outputOf(["sound", "prune", "intro", "--yes"]);

      expect(failedWith, 0, reason: "sound prune should run");
      expect(
        pruned,
        contains("Removed the sound intro (${introVoice.file})"),
        reason: "sound prune should say what it removed",
      );
      expect(
        (audioOf(introVoice).existsSync(), audioOf(tickSound).existsSync()),
        (false, true),
        reason: "only the audio of the unplayed sound should go",
      );
      expect(talk.readStudio((store) => store.sounds.keys.toList()), [
        tickSound.hash,
      ], reason: "only the played sound should be left");
      expect(
        await outputOf(["check", "intro"]),
        isNot(contains("sound prune")),
        reason: "check should name no prune once nothing is unplayed",
      );
    });

    test("sound prune keeps what the code of the talk names", () async {
      await studio([
        "clip",
        "add",
        "intro",
        "Launch/intro",
        tone("intro.wav", 600.ms),
      ]);
      final voice = clips().single.played;
      await studio(["clip", "rm", "intro", "Launch/intro"]);

      for (final name in [voice.name, voice.hash]) {
        final said = await outputOf(
          ["sound", "prune", "intro", "--yes"],
          timeline: {
            ..._timeline,
            "namedSounds": [name],
          },
        );
        expect(
          said,
          contains("none removed"),
          reason: "a sound a script plays by $name is in use",
        );
      }
      expect(
        audioOf(voice).existsSync(),
        isTrue,
        reason: "the audio the code plays should stay",
      );
    });

    test("sound prune keeps what the pubspec of the talk lists", () async {
      await studio([
        "clip",
        "add",
        "intro",
        "Launch/intro",
        tone("intro.wav", 600.ms),
      ]);
      final voice = clips().single.played;
      await studio(["clip", "rm", "intro", "Launch/intro"]);
      talk.listSounds([voice.name]);

      expect(
        await outputOf(["sound", "prune", "intro", "--yes"]),
        contains("none removed"),
        reason: "a sound under presentor: sounds: is in use",
      );
      expect(
        audioOf(voice).existsSync(),
        isTrue,
        reason: "the audio the pubspec lists should stay",
      );
    });

    test("sound prune removes nothing when the talk does not play", () async {
      await studio([
        "clip",
        "add",
        "intro",
        "Launch/intro",
        tone("intro.wav", 600.ms),
      ]);
      final voice = clips().single.played;
      await studio(["clip", "rm", "intro", "Launch/intro"]);

      await expectLater(
        runStudio(
          ["sound", "prune", "intro", "--yes"],
          folder: folder,
          timeline: (_) async => throw const CommandException("did not play"),
        ),
        throwsA(isA<CommandException>()),
        reason: "the prune should fail with why the talk did not play",
      );
      expect(
        audioOf(voice).existsSync(),
        isTrue,
        reason: "without a play no one knows what the code names",
      );
    });

    test(
      "fixed and attached sounds round trip and a circular edit is refused",
      () async {
        final take = tone("hit.wav", 300.ms);
        await studio([
          "clip",
          "add",
          "intro",
          "/time",
          take,
          "track=sound",
          "id=bell",
          "offset=1s",
        ]);
        await studio([
          "clip",
          "add",
          "intro",
          "/clip/bell",
          take,
          "track=sound",
          "id=echo",
        ]);
        expect(
          clips().map((c) => c.key),
          unorderedEquals(["/time", "/clip/bell"]),
          reason: "the file should preserve both placements",
        );
        final before = clips();
        final errors = await errorsOf([
          "clip",
          "set",
          "intro",
          "bell",
          "key=/clip/echo",
        ]);
        expect(
          errors,
          contains("Cannot attach"),
          reason: "a circular attachment should explain the refusal",
        );
        expect(clips(), before, reason: "a cycle should write nothing");
      },
    );

    test(
      "a chain follows a renamed take and survives removing two parents",
      () async {
        final take = tone("voice.wav", 300.ms);
        await studio([
          "clip",
          "add",
          "intro",
          "Launch/intro",
          take,
          "offset=100ms",
        ]);
        await studio([
          "clip",
          "add",
          "intro",
          "/clip/Launch/intro",
          take,
          "track=sound",
          "id=bell",
          "offset=200ms",
        ]);
        await studio([
          "clip",
          "add",
          "intro",
          "/clip/bell",
          take,
          "track=sound",
          "id=echo",
          "offset=300ms",
        ]);
        await studio([
          "clip",
          "set",
          "intro",
          "Launch/intro",
          "track=narration",
        ]);
        final parent = clips().singleWhere(
          (c) => c.track == ClipTrack.narration,
        );
        expect(
          clips().singleWhere((c) => c.id == "bell").parentId,
          parent.id,
          reason: "The effect follows the newly named recording",
        );
        await studio(["clip", "rm", "intro", parent.id, "bell"]);
        expect(
          clips().single.key,
          "Launch/intro",
          reason: "The survivor keeps the original cue",
        );
        expect(
          clips().single.offset,
          600.ms,
          reason: "Every removed parent contributes its offset exactly once",
        );
      },
    );

    test("clip set changing a track never loses or replaces a clip", () async {
      final take = tone("my take.wav", 300.ms);
      await studio(["clip", "add", "intro", "Launch/intro", take]);
      await studio(["clip", "add", "intro", "Launch/fall", take]);
      expect(failedWith, 0, reason: "two voices of one sound should be added");

      await studio([
        ...["clip", "set", "intro", "Launch/intro", "track=sound"],
        ...["Launch/fall", "track=sound"],
      ]);

      expect(failedWith, 0, reason: "both voices should move to the sounds");
      expect(
        [for (final clip in clips()) (clip.id, clip.key, clip.track)],
        unorderedEquals([
          ("my_take", "Launch/intro", ClipTrack.sound),
          ("my_take_2", "Launch/fall", ClipTrack.sound),
        ]),
        reason:
            "two clips of one sound leaving the voice track should each "
            "get an id of their own, made from the sound's name",
      );

      await studio(["clip", "add", "intro", "Launch/intro", take]);
      final before = clips();
      final errors = await errorsOf([
        ...["clip", "set", "intro", "my_take_2", "key=Launch/intro"],
        "track=voice",
      ]);

      expect(
        failedWith,
        64,
        reason: "a sound may not take a stage that has a voice",
      );
      expect(
        errors,
        contains("Launch/intro has a voice already"),
        reason: "the refusal should name the stage that has a voice",
      );
      expect(clips(), before, reason: "a refused set should change nothing");
    });

    test(
      "clip set moving one clip into the id another left keeps both whole",
      () async {
        final landing = {
          ..._timeline,
          "slides": [
            {
              "slide": 1,
              "id": "Launch",
              "stages": [
                for (final key in [
                  "Launch/intro",
                  "Launch/fall",
                  "Launch/land",
                ])
                  {"key": key, "beats": <Object?>[]},
              ],
            },
          ],
        };
        final first = tone("first.wav", 300.ms);
        final second = tone("second.wav", 500.ms);
        await studio(["clip", "add", "intro", "Launch/intro", first]);
        await studio(["clip", "add", "intro", "Launch/fall", second]);
        expect(failedWith, 0, reason: "a voice on each of two stages is added");

        await studio([
          ...["clip", "set", "intro", "Launch/fall", "key=Launch/land"],
          ...["Launch/intro", "key=Launch/fall"],
        ], timeline: landing);

        expect(failedWith, 0, reason: "both voices should move one stage on");
        expect(
          [for (final clip in clips()) (clip.key, clip.played.name)],
          unorderedEquals([
            ("Launch/fall", "first"),
            ("Launch/land", "second"),
          ]),
          reason:
              "the voice moved into the stage the other voice left should be "
              "written whole, with its own sound, and the other kept too",
        );
      },
    );

    test("a skipped edit is named after what was written and fails the "
        "command", () async {
      await studio([
        ...["clip", "add", "intro", "Launch/intro", tone("intro.wav", 300.ms)],
      ]);
      await studio([
        ...["clip", "add", "intro", "Launch/fall", tone("tick.wav", 100.ms)],
        "track=sound",
      ]);
      final [gone, kept] = clips();
      await studio(["clip", "rm", "intro", gone.id]);
      final lines = <String>[];
      final store = StudioStore.create(talk.studioFile);
      try {
        await IOOverrides.runZoned(
          (() async => writeStudioChange(
            store,
            (_) => StudioChange([
              for (final clip in [gone, kept])
                RowEdit.clipFields(clip.copyWith(gain: -6), {ClipField.gain}),
            ]),
            said: (applied) => [
              for (final clip in [gone, kept])
                if (applied.wroteClip(clip.id)) "Set the gain of ${clip.id}.",
            ],
          )).coded,
          stdout: () => _Lines(lines),
          stderr: () => _Lines(lines),
        );
      } finally {
        store.close();
      }

      expect(failedWith, 1, reason: "a skipped edit should fail the command");
      expect(lines, [
        "Set the gain of ${kept.id}.\n",
        allOf(contains("Skipped"), contains(gone.id)),
      ], reason: "the command should say what it wrote, then name the skip");
      expect(
        clips().single.gain,
        -6,
        reason: "the edit the file did not skip should be written",
      );
    });

    test("a mistyped sound of clip put stages nothing", () async {
      final voice = tone("intro.wav", 600.ms);
      await studio(["clip", "add", "intro", "Launch/intro", voice]);
      final old = File(p.join(talk.package.path, "audio", "oops.wav"))
        ..writeAsStringSync("not this talk's sound");
      ProcessResult git(List<String> arguments) =>
          Process.runSync("git", arguments, workingDirectory: root.path);
      for (final arguments in [
        ["init", "-q"],
        ["config", "user.email", "studio@example.com"],
        ["config", "user.name", "studio"],
        ["add", "."],
        ["commit", "-qm", "an old file under audio"],
      ]) {
        git(arguments);
      }
      old.deleteSync();
      git(["commit", "-qam", "gone"]);

      await studio([
        ...["clip", "put", "intro", "tock", "track=sound"],
        ...["key=Launch/intro", "sound=oops"],
      ]);

      expect(
        failedWith,
        64,
        reason: "a sound the talk lacks should be refused",
      );
      expect(
        "${git(["status", "--porcelain"]).stdout}",
        isEmpty,
        reason: "a refused clip put should stage or touch no file",
      );
    });

    test(
      "one voice per stage enforced and a second voice replaces it",
      () async {
        final first = tone("take1.wav", 600.ms);
        final second = tone("take2.wav", 900.ms);
        await studio(["clip", "add", "intro", "Launch/intro", first]);
        final out = <String>[];

        await IOOverrides.runZoned(
          () => studio(["clip", "add", "intro", "Launch/intro", second]),
          stdout: () => _Lines(out),
        );

        expect(failedWith, 0, reason: "a second voice should be taken");
        expect(
          [for (final clip in clips()) (clip.id, clip.played.name)],
          [("Launch/intro", "take2")],
          reason: "the stage should keep one voice, the second take",
        );
        expect(
          out.join(),
          allOf(
            contains("Replaced the voice clip Launch/intro"),
            contains("it played take1"),
          ),
          reason: "the command should say it replaced the first take",
        );
        expect(
          File(
            p.join(talk.package.path, "audio", "${File(first).sha256Hex}.wav"),
          ).existsSync(),
          isTrue,
          reason: "the first take's audio should stay until a prune",
        );
      },
    );

    test("the same audio added under two names is one sound", () async {
      final tick = tone("tick.wav", 100.ms);
      final copy = p.join(root.path, "click.wav");
      File(tick).copySync(copy);

      await studio([
        ...["clip", "add", "intro", "Launch/fall", tick, "track=sound"],
      ]);
      await studio([
        ...["clip", "add", "intro", "Launch/intro", copy, "track=sound"],
      ]);

      expect(failedWith, 0, reason: "both clips should be added");
      expect(
        [for (final clip in clips()) (clip.id, clip.played.hash)],
        [("click", File(tick).sha256Hex), ("tick", File(tick).sha256Hex)],
        reason: "two clips of the same audio should play one sound",
      );
      expect(
        Directory(p.join(talk.package.path, "audio")).listSync(),
        hasLength(1),
        reason: "the same audio should be one file in the talk",
      );
    });

    test("clip set to sound trims it", () async {
      final whoosh = tone("whoosh.wav", 300.ms, silence: 250.ms);
      await studio(["clip", "add", "intro", "Launch/fall", whoosh]);
      expect(
        clips().single.from,
        Duration.zero,
        reason: "a voice plays its sound whole",
      );

      await studio([
        ...["clip", "set", "intro", "Launch/fall", "track=sound"],
      ]);

      expect(failedWith, 0, reason: "a voice can become a sound");
      final sound = clips().single;
      expect(
        (sound.id, sound.track),
        ("whoosh", ClipTrack.sound),
        reason: "as a sound it should take its file's name as id",
      );
      expect(
        (sound.from - 250.ms).inMilliseconds.abs(),
        lessThanOrEqualTo(10),
        reason: "as a sound it should be trimmed where its sound is silent",
      );
    });

    test("check names a row that does not read and how to remove it", () async {
      final voice = tone("intro.wav", 600.ms);
      await studio(["clip", "add", "intro", "Launch/intro", voice]);
      final raw = sqlite3.open(talk.studioFile);
      try {
        raw.execute(
          "INSERT INTO clips (id, key, track, sound) VALUES "
          "('lost', 'Launch/intro', 'sound', '${"b" * 64}')",
        );
      } finally {
        raw.close();
      }

      final errors = await errorsOf(["check", "intro"]);

      expect(
        failedWith,
        1,
        reason: "a clip whose sound is gone should fail check",
      );
      expect(
        errors,
        allOf(
          contains("clips lost"),
          contains("remove it: presentor studio clip rm intro lost"),
        ),
        reason: "check should name the row and the command that removes it",
      );
      failedWith = 0;
      await studio(["clip", "rm", "intro", "lost"]);
      await studio(["check", "intro"]);
      expect(failedWith, 0, reason: "the printed command should fix the file");
    });

    test("out past the file end and non finite gain refused", () async {
      final voice = tone("intro.wav", 600.ms);
      await studio(["clip", "add", "intro", "Launch/intro", voice]);
      final before = clips();

      for (final (words, says) in [
        (["out=60s"], "past its end"),
        (["gain=Infinity"], "is no gain"),
        (["gain=NaN"], "is no gain"),
        (["gain=-Infinity"], "is no gain"),
      ]) {
        failedWith = 0;
        final errors = await errorsOf([
          ...["clip", "set", "intro", "Launch/intro", ...words],
        ]);
        expect(failedWith, 64, reason: "$words should be refused");
        expect(
          errors,
          allOf(contains(says), contains("Nothing was written")),
          reason: "$words should be refused with a clean message",
        );
        expect(clips(), before, reason: "$words should write nothing");
      }
      failedWith = 0;
      final errors = await errorsOf([
        ...["clip", "add", "intro", "Launch/fall", voice, "track=sound"],
        "out=60s",
      ]);
      expect(failedWith, 64, reason: "clip add should refuse a late out too");
      expect(
        errors,
        contains("past its end"),
        reason: "clip add should say why it refuses an out past the end",
      );
    });

    test("check reports clips on keys no play reaches", () async {
      final errors = <String>[];

      await IOOverrides.runZoned(
        () => studio(
          ["check", "intro"],
          timeline: {
            ..._timeline,
            "unreachedClips": [
              {"id": "lost", "key": "Launch/outro", "track": "sound"},
              {
                "id": "Launch/intro/rise",
                "key": "Launch/intro/rise",
                "track": "voice",
              },
            ],
          },
        ),
        stderr: () => _Lines(errors),
      );

      expect(failedWith, 1, reason: "clips no play reaches should fail check");
      expect(
        errors.join(),
        allOf(
          contains("lost (sound) on Launch/outro"),
          contains("Launch/intro/rise (voice)"),
          contains("presentor studio clip rm intro lost Launch/intro/rise"),
        ),
        reason:
            "check should name each clip the timeline found unreached and "
            "its fix",
      );
    });

    void olderFile(Map<String, int> holds) {
      final db = sqlite3.open(talk.studioFile);
      StudioStore.migrate(db, to: 2);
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

      expect(failedWith, 0, reason: "set on an older file should work");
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
        ..apply(
          StudioChange([
            RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 1.seconds),
          ]),
        )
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
        () => launcherDefines(folder.talks, p.join(root.path, "build")),
        throwsA(isA<StudioFileException>()),
        reason: "run and build should refuse a damaged file the same way",
      );
      expect(timelines, isEmpty, reason: "nothing should play a damaged file");
    });

    test("the command line prints the fix and exits non zero", () async {
      StudioStore.create(talk.studioFile)
        ..apply(
          StudioChange([
            RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 1.seconds),
          ]),
        )
        ..close();
      damageStudioFile(talk.studioFile);
      final cli = p.join(Directory.current.path, "bin", "presentor.dart");

      final result = await Process.run(dartExecutable, [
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

    test("a clip set during another writer's edit of that clip keeps "
        "both", () async {
      await studio([
        ...["clip", "add", "intro", "Launch/fall"],
        ...[tone("tick.wav", 100.ms), "track=sound"],
      ]);
      final held = ReceivePort();
      final holding = held.first;
      final path = talk.studioFile;
      final ready = held.sendPort;
      final done = Isolate.run(() => _holdAndNudge(path, ready));
      await holding;

      await studio(["clip", "set", "intro", "tick", "gain=-6dB"]);
      await done;

      expect(
        failedWith,
        0,
        reason: "the clip set should be written, not refused",
      );
      expect(
        [
          for (final clip in talk.readStudio((store) => store.clips))
            (clip.offset, clip.gain),
        ],
        [(30.ms, -6.0)],
        reason:
            "the other writer's offset and the clip set's gain should both stay",
      );
    });
  });

  test("reading a talk's studio file never writes it", () {
    final folder = Directory.systemTemp.createTempSync("studio_read");
    addTearDown(() => folder.deleteSync(recursive: true));
    final talk = Talk(WorkspacePackage("talk", folder.path), "deck");
    final db = File(talk.studioFile)..writeAsBytesSync(const []);

    expect(
      () => talk.readStudio((store) => store.overrides),
      throwsA(isA<StudioFileException>()),
      reason: "a file that stays empty is no talk without settings",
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
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 6.seconds),
          RowEdit.cell(StudioSetting.at.on("Launch/intro/rise@top"), 500.ms),
        ]),
      )
      ..close();
    final build = p.join(folder.path, "build");

    final flags = launcherDefines([intro, outro], build);

    expect(flags, [
      "--dart-define-from-file=${p.join(build, launcherDefinesFile)}",
    ], reason: "the settings should reach the build as one define file");
    final defines =
        jsonDecode(File(p.join(build, launcherDefinesFile)).readAsStringSync())
            as Map<String, Object?>;
    expect(jsonDecode(defines["PRESENTOR_STUDIO"]! as String), {
      "intro": {
        "settings": {
          "Launch/intro": {"hold": 6000},
          "Launch/intro/rise@top": {"at": 500},
        },
        "sounds": <Object?>[],
        "clips": <Object?>[],
      },
    }, reason: "each talk with settings should carry them by key and setting");
    expect(defines.keys, [
      "PRESENTOR_STUDIO",
    ], reason: "a build to hand out should name no folder of this computer");
  });

  test("a run names the folder of each talk, whatever it is called", () {
    final folder = Directory.systemTemp.createTempSync("studio_run");
    addTearDown(() => folder.deleteSync(recursive: true));
    final talk = Talk(
      WorkspacePackage("demo", p.join(folder.path, "a, b=1", "demo")),
      "deck",
    );
    Directory(talk.package.path).createSync(recursive: true);
    final build = p.join(folder.path, "build");

    expect(launcherDefines([talk], build, root: folder.path), [
      "--dart-define-from-file=${p.join(build, launcherDefinesFile)}",
    ], reason: "a talk without studio settings still has a folder");
    final defines =
        jsonDecode(File(p.join(build, launcherDefinesFile)).readAsStringSync())
            as Map<String, Object?>;
    expect(
      (
        (jsonDecode(defines["PRESENTOR_TALKS"]! as String) as Map)["demo"],
        defines["TALKS_ROOT"],
      ),
      (talk.package.path, folder.path),
      reason: "no character of a folder should be special",
    );
  });

  test("the whole studio layer reaches builds through the define file", () {
    final folder = Directory.systemTemp.createTempSync("studio_voice_build");
    addTearDown(() => folder.deleteSync(recursive: true));
    final intro = Talk(
      WorkspacePackage("intro", p.join(folder.path, "intro")),
      "deck",
    );
    Directory(intro.package.path).createSync();
    final sound = StudioSound(
      hash: "b" * 64,
      name: "intro",
      format: "wav",
      length: 4200.ms,
    );
    final bed = StudioSound(
      hash: "c" * 64,
      name: "bed",
      format: "wav",
      length: 30.seconds,
    );
    StudioStore.create(intro.studioFile)
      ..apply(
        StudioChange([
          for (final clip in [
            StudioClip(
              track: ClipTrack.voice,
              key: "Launch/intro",
              sound: TalkSound(sound),
              offset: 300.ms,
            ),
            StudioClip(
              id: "bed",
              track: ClipTrack.music,
              key: "Launch/intro",
              sound: TalkSound(bed),
              gain: -12,
            ),
          ])
            RowEdit.clip(clip.id, clip),
        ]),
      )
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.length.on("Launch/intro/rise"), 1.seconds),
        ]),
      )
      ..close();
    final build = p.join(folder.path, "build");

    launcherDefines([intro], build);

    final defines =
        jsonDecode(File(p.join(build, launcherDefinesFile)).readAsStringSync())
            as Map<String, Object?>;
    final carried = StudioLayer.fromJson(
      ((jsonDecode(defines["PRESENTOR_STUDIO"]! as String) as Map)["intro"]
              as Map)
          .cast<String, Object?>(),
    );
    expect(
      carried,
      intro.readStudio((store) => store.layer),
      reason: "a build should carry the whole layer: settings and clips",
    );
    expect(
      carried.overrides.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      4500.ms,
      reason: "the hold the voice clip gives should travel with its clip",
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

/// Holds the write lock of the studio file at [path] while it moves the
/// tick 30 ms, tells [ready] once it holds it, and commits a moment later,
/// as the studio writing that clip while a command runs.
void _holdAndNudge(String path, SendPort ready) {
  final db = sqlite3.open(path)
    ..execute("BEGIN IMMEDIATE")
    ..execute("UPDATE clips SET offset_ms = 30 WHERE id = 'tick'");
  ready.send(true);
  sleep(300.ms);
  db
    ..execute("COMMIT")
    ..close();
}
