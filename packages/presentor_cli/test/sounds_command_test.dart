import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/doctor/doctor_finding.dart";
import "package:presentor_cli/src/doctor/sound_checks.dart";
import "package:presentor_cli/src/sounds/sounds_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_cli/src/studio/studio_git_setup.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

import "studio_test_files.dart";

/// A deck timeline of one slide whose beats hit sound kinds: whoosh at the
/// start of rise, pop at the end of land, and whoosh at drop in both
/// rounds of the loop bounce. Its kinds are read from `kinds` alone.
const _timeline = <String, Object?>{
  "slides": [
    {
      "slide": 1,
      "id": "Launch",
      "stages": [
        {
          "key": "Launch/intro",
          "beats": [
            {"key": "Launch/intro/rise", "marks": <Object?>[]},
            {"key": "Launch/intro/land", "marks": <Object?>[]},
            {"key": "Launch/intro/bounce#1/drop", "marks": <Object?>[]},
            {"key": "Launch/intro/bounce#2/drop", "marks": <Object?>[]},
            {"key": "Launch/intro/still", "marks": <Object?>[]},
          ],
        },
      ],
    },
  ],
  "kinds": {
    "Launch/intro/rise": {"name": "whoosh", "importance": "low"},
    "Launch/intro/land@end": {"name": "pop", "importance": "normal"},
    "Launch/intro/bounce#1/drop": {"name": "whoosh", "importance": "low"},
    "Launch/intro/bounce#2/drop": {"name": "whoosh", "importance": "low"},
  },
  "unreached": <String, Object?>{},
  "unreachedClips": <Object?>[],
  "silentKinds": ["rise"],
  "namedSounds": <Object?>[],
};

/// A mono 16 bit WAV at 48 kHz of a [hertz] tone of [peak], 300 ms long.
List<int> _tone(double hertz, {double peak = 0.3}) => wavOf([
  for (var i = 0; i < 14400; i++)
    (sin(2 * pi * hertz * i / 48000) * peak * 32767).round(),
], rate: 48000);

void main() {
  late Directory root;
  late TalksFolder folder;
  late Talk talk;

  setUp(() {
    root = Directory.systemTemp.createTempSync("sounds_cli");
    writeFiles(
      root.path,
      FolderTemplate(
        talk: "intro",
        framework: PathFramework("/src/presentor"),
      ).files,
    );
    folder = TalksFolder.read(root.path);
    talk = folder.talks.single;
    failedWith = 0;
  });
  tearDown(() {
    failedWith = 0;
    root.deleteSync(recursive: true);
  });

  String wav(String name, double hertz, {double peak = 0.3}) {
    final path = p.join(root.path, "$name.wav");
    File(path).writeAsBytesSync(_tone(hertz, peak: peak));
    return path;
  }

  Future<String> outputOf(Future<void> Function() run) async {
    final out = <String>[];
    await IOOverrides.runZoned(
      run,
      stdout: () => _Lines(out),
      stderr: () => _Lines(out),
    );
    return out.join();
  }

  Future<void> sounds(
    List<String> arguments, {
    List<String> named = const [],
  }) => (() => runSounds(
    arguments,
    folder: folder,
    timeline: (arguments) async => DeckReport(
      json: {
        "talks": {
          "intro": {"namedSounds": named},
        },
      },
    ),
  )).coded();

  Future<void> studio(
    List<String> arguments, {
    Map<String, Object?> timeline = _timeline,
  }) => (() => runStudio(
    arguments,
    folder: folder,
    timeline: (_) async => DeckReport(text: "timeline\n", json: timeline),
  )).coded();

  SoundLibrary library() => folder.readLibrary((store) => store.library);

  group("presentor sounds", () {
    test("add measures loudness in Dart and evens the group", () async {
      await sounds([
        ...["add", "whoosh", wav("soft", 300, peak: 0.1)],
        ...["source=https://example.org/soft", "license=CC0-1.0", "author=A"],
      ]);
      await sounds([
        ...["add", "whoosh", wav("loud", 500, peak: 0.4)],
        ...["source=own", "license=CC0-1.0", "author=B"],
      ]);

      expect(failedWith, 0, reason: "both sounds should be added");
      final group = library().groupOf("whoosh");
      expect([for (final sound in group) sound.name]..sort(), [
        "loud",
        "soft",
      ], reason: "both sounds should be in the whoosh group");
      final gains = {for (final sound in group) sound.name: sound.evenedGain};
      expect(
        gains["soft"]! - gains["loud"]!,
        closeTo(12.04, 0.2),
        reason:
            "a sound a quarter as loud should be raised 12 dB more, so the "
            "group sounds even",
      );
      for (final sound in group) {
        expect(
          File(p.join(root.path, SoundLibrary.folder, sound.file)).existsSync(),
          isTrue,
          reason:
              "the audio of ${sound.name} should be in sounds/audio by hash",
        );
      }
    });

    test("list names each kind with its sounds and their credits", () async {
      await sounds([
        ...["add", "pop", wav("bubble", 800)],
        ...["source=own", "license=CC0-1.0", "author=A"],
      ]);
      final listed = await outputOf(() => sounds(["list"]));
      expect(
        listed,
        allOf(contains("pop"), contains("bubble"), contains("CC0-1.0")),
        reason: "list should show the kind, its sound and its license",
      );
    });

    test(
      "rm takes a sound out of its group; its audio stays until prune",
      () async {
        await sounds([
          ...["add", "pop", wav("bubble", 800)],
          ...["source=own", "license=CC0-1.0", "author=A"],
        ]);
        final sound = library().groupOf("pop").single;
        await sounds(["rm", "pop", "bubble"]);

        expect(
          library().groupOf("pop"),
          isEmpty,
          reason: "rm should take the sound out of the pop group",
        );
        expect(
          library().sounds.containsKey(sound.hash),
          isTrue,
          reason: "the sound itself should stay, as sounds only grow",
        );
        await sounds(["prune", "--yes"]);
        expect(
          (
            library().sounds.containsKey(sound.hash),
            File(
              p.join(root.path, SoundLibrary.folder, sound.file),
            ).existsSync(),
          ),
          (false, false),
          reason: "prune should remove a sound in no group, and its audio",
        );
      },
    );

    test("prune lists first, and keeps what a talk plays by name", () async {
      await sounds([
        ...["add", noKind, wav("theme", 800)],
        ...["source=own", "license=CC0-1.0", "author=A"],
      ]);
      final theme = library().sounds.values.single;

      expect(
        await outputOf(() => sounds(["prune"])),
        allOf(contains("theme"), contains("presentor sounds prune --yes")),
        reason: "a prune should first say what would go",
      );
      await sounds(["prune", "--yes"], named: ["theme"]);
      expect(library().sounds.keys, [
        theme.hash,
      ], reason: "the music a lane plays by name is in use");
      await sounds(["prune", "--yes"]);
      expect(
        library().sounds,
        isEmpty,
        reason: "a sound nothing plays should go once that is confirmed",
      );
    });

    test("prune keeps what the pubspec of a talk lists", () async {
      await sounds([
        ...["add", noKind, wav("buzzer", 800)],
        ...["source=own", "license=CC0-1.0", "author=A"],
      ]);
      final buzzer = library().sounds.values.single;
      talk.listSounds(["buzzer"]);

      await sounds(["prune", "--yes"]);
      expect(library().sounds.keys, [
        buzzer.hash,
      ], reason: "a sound under presentor: sounds: is in use");
    });

    test("add refuses a sound without a license", () async {
      final said = await outputOf(
        () => sounds(["add", "pop", wav("bubble", 800)]),
      );
      expect(
        failedWith,
        64,
        reason: "a sound without its license should be refused",
      );
      expect(
        said,
        contains("license="),
        reason: "every library sound needs its license and where it is from",
      );
    });

    test("CREDITS.md is written from the library on every change", () async {
      await sounds([
        ...["add", "pop", wav("bubble", 800)],
        ...["source=https://example.org/bubble", "license=CC0-1.0", "author=A"],
      ]);
      final credits = File(
        p.join(root.path, SoundLibrary.folder, SoundLibrary.creditsFile),
      ).readAsStringSync();
      expect(
        credits,
        library().credits,
        reason: "CREDITS.md should be what the library's rows say",
      );
      expect(
        credits,
        contains("https://example.org/bubble"),
        reason: "the credits should name where each sound is from",
      );
    });

    test("starter copies about 20 CC0 sounds with credits", () async {
      await sounds(["starter"]);

      final read = library();
      expect(
        read.sounds.length,
        inInclusiveRange(15, 25),
        reason: "the starter pack should hold about 20 sounds",
      );
      for (final sound in read.sounds.values) {
        expect(
          (
            sound.license,
            sound.author,
            sound.source?.startsWith("https://kenney.nl/"),
          ),
          ("CC0-1.0", "Kenney", true),
          reason: "${sound.name} should be a CC0 sound of Kenney with its page",
        );
        expect(
          File(p.join(root.path, SoundLibrary.folder, sound.file)).existsSync(),
          isTrue,
          reason: "the audio of ${sound.name} should be copied",
        );
      }
      final bytes =
          Directory(p.join(root.path, SoundLibrary.folder, StudioSound.folder))
              .listSync()
              .whereType<File>()
              .fold<int>(0, (sum, file) => sum + file.lengthSync());
      expect(
        bytes,
        lessThan(3 * 1024 * 1024),
        reason: "the pack should stay small",
      );
      expect(
        read.groups.keys.toSet(),
        containsAll(["whoosh", "pop", "click"]),
        reason: "the starter should group its sounds into useful kinds",
      );
      await sounds(["starter"]);
      expect(
        library().sounds.length,
        read.sounds.length,
        reason: "running starter again should add nothing twice",
      );
    });
  });

  group("picks in the talk", () {
    Future<void> addWhooshes() async {
      for (final (name, hertz) in [("a", 300.0), ("b", 400.0)]) {
        await sounds([
          ...["add", "whoosh", wav("whoosh_$name", hertz)],
          ...["source=own", "license=CC0-1.0", "author=A"],
        ]);
      }
    }

    test("a pin names a library sound by hash with no copy, and prune keeps "
        "it and credits list it", () async {
      await addWhooshes();
      final pinned = library().groupOf("whoosh").last;

      await studio(["pin", "intro", "Launch/intro/rise", pinned.name]);
      expect(failedWith, 0, reason: "the pin should be written");
      final (clips, held) = talk.readStudio(
        (store) => (store.clips, store.sounds),
      );
      expect(
        (clips.single.track, clips.single.id, clips.single.sound),
        (ClipTrack.pick, "Launch/intro/rise", PinnedSound(pinned.hash)),
        reason: "a pin should be a pick row keyed by its key, naming the hash",
      );
      expect(
        held,
        isEmpty,
        reason: "a pin should hold no sound row of its own in the talk",
      );
      expect(
        File(p.join(talk.package.path, pinned.file)).existsSync(),
        isFalse,
        reason: "a pin should copy no audio into the talk",
      );

      await sounds(["rm", "whoosh", pinned.name]);
      await sounds(["prune", "--yes"]);
      expect(
        library().sounds.containsKey(pinned.hash),
        isTrue,
        reason: "prune should keep a sound a talk pins, even in no group",
      );
      expect(
        File(p.join(folder.libraryFolder, pinned.file)).existsSync(),
        isTrue,
        reason: "prune should keep the audio of a pinned sound",
      );
      expect(
        File(
          p.join(folder.libraryFolder, SoundLibrary.creditsFile),
        ).readAsStringSync(),
        contains(pinned.name),
        reason: "CREDITS.md should list every sound a film can play",
      );

      await studio(["unpin", "intro", "Launch/intro/rise"]);
      expect(
        talk.readStudio((store) => store.clips),
        isEmpty,
        reason: "unpin of a row that changes nothing else should remove it",
      );
      await sounds(["prune", "--yes"]);
      expect(
        library().sounds.containsKey(pinned.hash),
        isFalse,
        reason: "prune should remove a sound in no group once no talk pins it",
      );
    });

    test("a pin takes any sound of the library, and needs a beat that hits a "
        "kind", () async {
      await addWhooshes();
      await sounds([
        ...["add", "pop", wav("bubble", 900)],
        ...["source=own", "license=CC0-1.0", "author=A"],
      ]);
      final said = await outputOf(
        () => studio(["pin", "intro", "Launch/intro/rise", "bubble"]),
      );
      expect(
        said,
        contains("Pinned Launch/intro/rise to bubble"),
        reason: "one beat may play a sound of another kind",
      );
      expect(
        await outputOf(
          () => studio(["pin", "intro", "Launch/intro/rise", "nothing"]),
        ),
        contains("whoosh_a"),
        reason: "a refusal should name what the kind has",
      );
      expect(
        failedWith,
        64,
        reason: "a sound the library lacks should be refused",
      );
      failedWith = 0;
      await studio(["pin", "intro", "Launch/intro/still", "whoosh_a"]);
      expect(
        failedWith,
        64,
        reason: "a beat that hits no kind has no pick to pin",
      );
    });

    test("only a pin sets a pick's sound: clip set and clip put refuse "
        "it", () async {
      await addWhooshes();
      await studio(["pin", "intro", "Launch/intro/rise", "whoosh_a"]);
      final pinned = talk.readStudio((store) => store.clips).single.sound;
      for (final words in [
        ["clip", "set", "intro", "Launch/intro/rise", "sound=whoosh_b"],
        ["clip", "set", "intro", "Launch/intro/rise", "sound=auto"],
        [
          ...["clip", "put", "intro", "Launch/intro/rise", "track=pick"],
          ...["key=Launch/intro/rise", "sound=${"a" * 64}"],
        ],
      ]) {
        failedWith = 0;
        final said = await outputOf(() => studio(words));
        expect(failedWith, 64, reason: "${words.join(" ")} should be refused");
        expect(
          said,
          contains("presentor studio pin"),
          reason: "the refusal of ${words.join(" ")} should point to pin",
        );
      }
      failedWith = 0;
      await studio([
        ...["clip", "put", "intro", "Launch/intro/rise", "track=pick"],
        ...["key=Launch/intro/rise", "gain=-3"],
      ]);
      final clip = talk.readStudio((store) => store.clips).single;
      expect(
        (failedWith, clip.sound, clip.gain),
        (0, pinned, -3.0),
        reason: "a put of a pick without its sound should keep its pin",
      );
    });

    test("a put of one round under a covering pin keeps the pin", () async {
      await addWhooshes();
      await studio(["pin", "intro", "Launch/intro/bounce/drop", "whoosh_a"]);
      final pinned = talk.readStudio((store) => store.clips).single.sound;
      await studio([
        ...["clip", "put", "intro", "Launch/intro/bounce#2/drop"],
        ...["track=pick", "key=Launch/intro/bounce#2/drop", "gain=-3"],
      ]);
      final round = talk
          .readStudio((store) => store.clips)
          .where((clip) => clip.key == "Launch/intro/bounce#2/drop")
          .single;
      expect(
        (failedWith, round.sound, round.gain),
        (0, pinned, -3.0),
        reason:
            "a put of a round without its sound should keep the pin of the "
            "row that covers it",
      );
    });

    test("a pinned pick's cut is checked against its library sound", () async {
      await addWhooshes();
      await studio(["pin", "intro", "Launch/intro/rise", "whoosh_a"]);
      final said = await outputOf(
        () => studio(["clip", "set", "intro", "Launch/intro/rise", "in=500ms"]),
      );
      expect(
        failedWith,
        64,
        reason: "a cut past the 300 ms pinned sound should be refused",
      );
      expect(
        said,
        contains("keeps nothing"),
        reason: "the refusal should say the cut keeps nothing",
      );
      expect(
        talk.readStudio((store) => store.clips).single.cutIn,
        isNull,
        reason: "nothing should be written",
      );
    });

    test("pin and unpin of one round start from the covering row", () async {
      await addWhooshes();
      await studio(["pin", "intro", "Launch/intro/bounce/drop", "whoosh_a"]);
      await studio([
        "clip",
        "set",
        "intro",
        "Launch/intro/bounce/drop",
        "gain=-6",
      ]);
      final said = await outputOf(
        () => studio(["unpin", "intro", "Launch/intro/bounce#2/drop"]),
      );
      expect(
        said,
        contains(
          "Launch/intro/bounce#2/drop plays the library's pick of "
          "whoosh again",
        ),
        reason: "unpinning a round the covering row pins should free it",
      );
      final rows = {
        for (final clip in talk.readStudio((store) => store.clips))
          clip.id: clip,
      };
      expect(
        (
          rows["Launch/intro/bounce#2/drop"]?.sound,
          rows["Launch/intro/bounce#2/drop"]?.gain,
          rows["Launch/intro/bounce/drop"]?.sound,
        ),
        (
          const AutoSound(),
          -6.0,
          PinnedSound(
            library()
                .groupOf("whoosh")
                .singleWhere((sound) => sound.name == "whoosh_a")
                .hash,
          ),
        ),
        reason:
            "the round should keep the covering gain, and the covering "
            "row its pin",
      );
      final again = await outputOf(
        () => studio(["unpin", "intro", "Launch/intro/bounce#2/drop"]),
      );
      expect(
        again,
        contains("plays the library's pick already"),
        reason: "a round already free has nothing to unpin",
      );
    });

    test("check names a kind with no group, which stays silent", () async {
      final said = await outputOf(() => studio(["check", "intro"]));
      expect(failedWith, 1, reason: "a silent kind should fail the check");
      expect(
        said,
        allOf(contains("rise"), contains("presentor sounds")),
        reason: "check should name the silent kind and how to give it sounds",
      );
    });

    test("check names an orphaned pick row, a lost pin and an empty "
        "cut", () async {
      final said = await outputOf(
        () => studio(
          ["check", "intro"],
          timeline: {
            ..._timeline,
            "silentKinds": <Object?>[],
            "unreachedClips": [
              {
                "id": "Launch/intro/gone",
                "key": "Launch/intro/gone",
                "track": "pick",
              },
            ],
            "unknownPins": [
              {"key": "Launch/intro/rise", "sound": "f" * 64},
            ],
            "emptyPicks": [
              {
                "key": "Launch/intro/bounce#1/drop",
                "sound": "d" * 64,
                "kind": "whoosh",
              },
            ],
          },
        ),
      );
      expect(
        failedWith,
        1,
        reason: "an orphaned row and a lost pin should fail",
      );
      expect(
        said,
        allOf(
          contains("Launch/intro/gone (pick)"),
          contains("Launch/intro/rise: ${"f" * 64}"),
          contains("Launch/intro/bounce#1/drop: ${"d" * 64}"),
        ),
        reason:
            "check should name the pick row no sound hits, the pin the "
            "library lacks and the cut that keeps nothing",
      );
    });

    test("doctor names a kind a talk's play hits that no group has", () {
      const played = KindsPlayed(
        {
          "intro": [SoundKind("whoosh")],
        },
        silent: {
          "intro": ["whoosh"],
        },
      );
      final finding = soundKindsFinding(played);
      expect(
        (finding.check, finding.level),
        ("Sound kinds", DoctorLevel.problem),
        reason: "a kind with no sounds should be a doctor problem",
      );
      expect(
        "${finding.message} ${finding.fix}",
        allOf(
          contains("whoosh"),
          contains("intro"),
          contains("presentor sounds"),
        ),
        reason:
            "doctor should name the kind, the talk that uses it and the fix",
      );
      expect(
        soundKindsFinding(
          const KindsPlayed({
            "intro": [SoundKind("whoosh")],
          }),
        ).level,
        DoctorLevel.ok,
        reason: "a kind its timeline does not name silent is no problem",
      );
      final failed = soundKindsFinding(
        const KindsUnplayed("intro.dart:3:1: Error: Expected ';'"),
      );
      expect(
        failed.level,
        DoctorLevel.problem,
        reason: "talks that do not compile cannot be presented",
      );
      expect(
        failed.message,
        contains("intro.dart:3:1: Error: Expected ';'"),
        reason: "the first error should say where to look",
      );
      final waits = soundKindsFinding(const KindsWaiting());
      expect(
        waits.level,
        DoctorLevel.warning,
        reason: "talks not played yet should be a warning",
      );
      expect(
        waits.message,
        contains("waits on the problems above"),
        reason: "a play skipped for other problems should say it waits",
      );
    });

    test("doctor warns of a kind given two importances across the "
        "folder", () {
      const played = KindsPlayed({
        "intro": [SoundKind("whoosh", importance: SoundImportance.low)],
        "outro": [SoundKind("whoosh", importance: SoundImportance.high)],
      });
      final finding = kindImportanceFinding(played);
      expect(
        finding.level,
        DoctorLevel.warning,
        reason: "two importances of one kind should be a warning",
      );
      expect(
        finding.message,
        allOf(
          contains("whoosh"),
          contains("low in intro"),
          contains("high in outro"),
        ),
        reason: "two talks giving one kind two importances should be named",
      );
      expect(
        kindImportanceFinding(
          const KindsPlayed({
            "intro": [SoundKind("whoosh", importance: SoundImportance.low)],
          }),
        ).level,
        DoctorLevel.ok,
        reason: "one importance per kind is fine",
      );
    });

    test("doctor suggests variation without blocking a build", () {
      final finding = repeatedEffectsFinding(
        KindsPlayed.ofTimelines({
          "talks": {
            "quiz": {
              "repeatedEffects": {"chime": "3 times in 4s near score"},
            },
            "quiet": <String, Object?>{},
          },
        }),
      );
      expect(
        finding.level,
        DoctorLevel.warning,
        reason: "repetition is advice",
      );
      expect(
        finding.message,
        allOf(
          contains("quiz"),
          contains("chime"),
          contains("score"),
          isNot(contains("quiet")),
        ),
        reason: "the author needs a specific recording and location",
      );
      expect(
        finding.fix,
        contains("pitchSpread"),
        reason: "the suggestion should name the available setting",
      );
    });

    test("doctor reads each talk's kinds from the timeline of every "
        "talk", () {
      final played = KindsPlayed.ofTimelines({
        "talks": {
          "intro": _timeline,
          "outro": {"kinds": <String, Object?>{}},
        },
      });
      expect(
        played.silent,
        {
          "intro": ["rise"],
          "outro": <String>[],
        },
        reason:
            "each talk's silent kinds should come from its timeline, which "
            "played against the library",
      );
      expect(played.talks, {
        "intro": [
          const SoundKind("whoosh", importance: SoundImportance.low),
          const SoundKind("pop"),
          const SoundKind("whoosh", importance: SoundImportance.low),
          const SoundKind("whoosh", importance: SoundImportance.low),
        ],
        "outro": <SoundKind>[],
      }, reason: "each talk's kinds should come from its timeline's kinds");
    });

    test("prune refuses while a talk has a pick conflict", () async {
      await addWhooshes();
      final whooshes = library().groupOf("whoosh");
      String file(String name, StudioSound? sound) {
        final path = p.join(root.path, "$name.db");
        StudioStore.create(path)
          ..apply(
            StudioChange([
              if (sound != null)
                RowEdit.clip(
                  "Launch/intro/rise",
                  StudioClip(
                    track: ClipTrack.pick,
                    key: "Launch/intro/rise",
                    sound: PinnedSound(sound.hash),
                  ),
                ),
            ]),
          )
          ..close();
        return path;
      }

      final base = file("base", null);
      final theirs = file("theirs", whooshes.last);
      File(file("ours", whooshes.first)).copySync(talk.studioFile);
      mergeStudio(base: base, ours: talk.studioFile, theirs: theirs);
      await sounds(["rm", "whoosh", whooshes.last.name]);
      final said = await outputOf(() => sounds(["prune", "--yes"]));
      expect(
        failedWith,
        64,
        reason: "prune should refuse while a conflict stands",
      );
      expect(
        said,
        allOf(contains("intro"), contains("conflict")),
        reason: "prune should name the talk with a conflict",
      );
      expect(
        library().sounds.containsKey(whooshes.last.hash),
        isTrue,
        reason: "the sound the other side pins should be kept",
      );
    });

    test("prune keeps the sound of an orphaned pin", () async {
      await addWhooshes();
      final pinned = library().groupOf("whoosh").last;
      StudioStore.create(talk.studioFile)
        ..apply(
          StudioChange([
            RowEdit.clip(
              "Launch/intro/gone",
              StudioClip(
                track: ClipTrack.pick,
                key: "Launch/intro/gone",
                sound: PinnedSound(pinned.hash),
              ),
            ),
          ]),
        )
        ..close();
      await sounds(["rm", "whoosh", pinned.name]);
      await sounds(["prune", "--yes"]);
      expect(
        library().sounds.containsKey(pinned.hash),
        isTrue,
        reason: "a pin no beat hits should keep its sound until it is removed",
      );
    });
  });

  group("merges by row", () {
    test("pins on two keys merge clean; the same key conflicts", () async {
      String file(String name, List<StudioClip> clips) {
        final path = p.join(root.path, "$name.db");
        StudioStore.create(path)
          ..apply(
            StudioChange([
              for (final clip in clips) RowEdit.clip(clip.id, clip),
            ]),
          )
          ..close();
        return path;
      }

      StudioClip pin(String key, String name) => StudioClip(
        track: ClipTrack.pick,
        key: key,
        sound: PinnedSound(sha256Of(name)),
      );

      final base = file("base", const []);
      final ours = file("ours", [pin("S/a", "x")]);
      final theirs = file("theirs", [pin("S/b", "y")]);
      expect(
        mergeStudio(base: base, ours: ours, theirs: theirs),
        isEmpty,
        reason: "pins on two keys should merge as rows",
      );
      final merged = StudioStore.read(ours, (store) => store.clips);
      expect(
        [for (final clip in merged) clip.id],
        ["S/a", "S/b"],
        reason: "the merge should hold both pins",
      );

      final ours2 = file("ours2", [pin("S/a", "x")]);
      final theirs2 = file("theirs2", [pin("S/a", "y")]);
      final conflicts = mergeStudio(base: base, ours: ours2, theirs: theirs2);
      expect(
        [
          for (final conflict in conflicts)
            "${conflict.table} ${jsonEncode(conflict.key)}",
        ],
        [
          "clips ${jsonEncode(["S/a"])}",
        ],
        reason: "two pins of one key should conflict on that row",
      );
    });

    test("two branches adding sounds to a group merge clean", () async {
      String file(String name, List<String> sounds) {
        final path = p.join(root.path, "$name.db");
        StudioStore.create(path, schema: StudioSchema.library)
          ..apply(
            StudioChange([
              for (final name in sounds) ...[
                RowEdit.sound(
                  sha256Of(name),
                  StudioSound(
                    hash: sha256Of(name),
                    name: name,
                    format: "wav",
                    length: 300.ms,
                  ),
                ),
                RowEdit.group("whoosh", sha256Of(name)),
              ],
            ]),
          )
          ..close();
        return path;
      }

      final base = file("base", ["a"]);
      final ours = file("ours", ["a", "b"]);
      final theirs = file("theirs", ["a", "c"]);
      expect(
        mergeStudio(base: base, ours: ours, theirs: theirs),
        isEmpty,
        reason: "adding sounds on two branches should never conflict",
      );
      expect(
        [
          for (final sound in StudioStore.read(
            ours,
            (store) => store.library,
            schema: StudioSchema.library,
          ).groupOf("whoosh"))
            sound.name,
        ]..sort(),
        ["a", "b", "c"],
        reason: "the merged library should hold every added sound",
      );
    });
  });

  group("git", () {
    test("the library db merges by row and its audio is in Git LFS", () {
      final requirements = [
        ...studioGitRequirements(root.path),
        ...audioLfsRequirements(root.path),
      ].map((requirement) => "$requirement").join("\n");
      expect(
        requirements,
        allOf(
          contains("sounds/library.db -text merge=presentor-studio"),
          contains("sounds/audio/** filter=lfs"),
        ),
        reason: "git should merge the library by row and keep its audio in LFS",
      );
    });

    test("the guide and the skill name sound kinds and the library", () {
      final framework = p.normalize(p.join(Directory.current.path, "..", ".."));
      final guide = File(
        p.join(framework, "doc", "guide.md"),
      ).readAsStringSync();
      final skill = File(
        p.join(framework, ".claude", "skills", "presentor", "SKILL.md"),
      ).readAsStringSync();
      for (final (name, text) in [("guide", guide), ("skill", skill)]) {
        expect(
          text,
          allOf(
            contains("SoundKind"),
            contains("presentor sounds"),
            contains("studio pin"),
          ),
          reason: "the $name should teach kinds, the library and pins",
        );
      }
    });
  });
}

/// A made up sha256 of [name].
String sha256Of(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

class _Lines implements Stdout {
  _Lines(this.lines);

  final List<String> lines;

  @override
  void write(Object? object) => lines.add("$object");

  @override
  void writeln([Object? object = ""]) => lines.add("$object\n");

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
