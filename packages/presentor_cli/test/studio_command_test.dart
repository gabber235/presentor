import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/run_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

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
      expect(keys.kindOf(key), kind, reason: "$key should set a ${kind.name}");
    }
  });

  test("unknown key rejected with the nearest keys", () {
    expect(
      () => keys.kindOf("Launch/intro/rize"),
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
      () => keys.kindOf("Launch/fall/bounce#3/drop"),
      throwsA(isA<FormatException>()),
      reason: "a round no play reaches is unknown too",
    );
  });

  group("writes", () {
    late Directory folder;
    late String db;
    setUp(() {
      folder = Directory.systemTemp.createTempSync("studio_command");
      db = p.join(folder.path, StudioStore.file);
    });
    tearDown(() => folder.deleteSync(recursive: true));

    test("set picks hold, length or at from the key, many at once", () {
      final written = studioSet(db, keys, [
        ("Launch/intro", "6.5s"),
        ("Launch/intro/rise", "1400ms"),
        ("Launch/intro/rise@top", "0.5s"),
        ("Launch/fall/bounce/drop", "300ms"),
      ]);

      expect(
        written,
        {
          (key: "Launch/intro", setting: StudioSetting.hold): 6500,
          (key: "Launch/intro/rise", setting: StudioSetting.length): 1400,
          (key: "Launch/intro/rise@top", setting: StudioSetting.at): 500,
          (key: "Launch/fall/bounce/drop", setting: StudioSetting.length): 300,
        },
        reason: "a stage key sets a hold, a beat key a length, a mark its time",
      );
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(
        store.overrides,
        Overrides(
          holds: {"Launch/intro": 6500.ms},
          beats: {
            "Launch/intro/rise": 1400.ms,
            "Launch/fall/bounce/drop": 300.ms,
          },
          marks: {"Launch/intro/rise@top": 500.ms},
        ),
        reason: "every pair should be written through the store",
      );
    });

    test("set writes nothing when one pair is wrong", () {
      for (final pairs in [
        [("Launch/intro", "6s"), ("Launch/intro", "soon")],
        [("Launch/intro", "6s"), ("Launch/intro/rize", "1s")],
      ]) {
        expect(
          () => studioSet(db, keys, pairs),
          throwsA(isA<FormatException>()),
          reason: "$pairs holds a value or key that does not read",
        );
      }
      expect(
        File(db).existsSync(),
        isFalse,
        reason: "a refused set should not even make the file",
      );
    });

    test("set resolves the conflict a merge left on its cell", () {
      studioSet(db, keys, [
        ("Launch/intro", "1s"),
        ("Launch/intro/rise", "1s"),
      ]);
      sqlite3.open(db)
        ..execute(
          "INSERT INTO conflicts VALUES "
          "('Launch/intro', 'hold', 500, 1000, 2000), "
          "('Launch/intro/rise', 'length', 500, 1000, 2000)",
        )
        ..close();

      studioSet(db, keys, [("Launch/intro", "2s")]);

      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(store.conflicts.map((conflict) => conflict.key), [
        "Launch/intro/rise",
      ], reason: "only the cell that was set should be resolved");
    });

    test("unset removes many keys at once", () {
      studioSet(db, keys, [
        ("Launch/intro", "1s"),
        ("Launch/fall/bounce/drop", "300ms"),
        ("Launch/intro/rise", "1s"),
      ]);
      expect(
        studioUnset(db, ["Launch/intro", "Launch/fall/bounce/drop"]),
        2,
        reason: "unset should say how many settings it removed",
      );
      expect(
        studioUnset(db, ["Launch/intro"]),
        0,
        reason: "a second unset finds nothing",
      );
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(
        store.overrides,
        Overrides(beats: {"Launch/intro/rise": 1.seconds}),
        reason: "only the keys named should be removed",
      );
    });

    test("unset of a talk without a studio file makes none", () {
      expect(
        studioUnset(db, ["Launch/intro"]),
        0,
        reason: "there is nothing to remove",
      );
      expect(File(db).existsSync(), isFalse, reason: "no file should appear");
    });
  });

  test("reading a talk's studio file never writes it", () {
    final folder = Directory.systemTemp.createTempSync("studio_read");
    addTearDown(() => folder.deleteSync(recursive: true));
    final talk = Talk(WorkspacePackage("talk", folder.path), "deck");
    final db = File(studioFileOf(talk))..writeAsBytesSync(const []);

    expect(
      readStudio(talk, (store) => store.overrides),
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
    StudioStore.create(studioFileOf(intro))
      ..write({
        (key: "Launch/intro", setting: StudioSetting.hold): 6000,
        (key: "Launch/intro/rise@top", setting: StudioSetting.at): 500,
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
    expect(
      File(p.join(intro.package.path, "lib", "studio.g.dart")).existsSync(),
      isFalse,
      reason: "no Dart copy should be written into the talk",
    );
  });
}
