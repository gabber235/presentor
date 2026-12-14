import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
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

  test("set picks hold beat or mark from the key", () {
    for (final (key, kind) in [
      ("Launch/intro", StudioKind.hold),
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

    test("set writes the row of its kind and clears its conflict", () {
      File(conflictsFileOf(db)).writeAsStringSync(
        "CONFLICT\n\n"
        "table holds  key Launch/intro  column ms\n  base   1\n\n"
        "Then: git add\n",
      );

      final kind = studioSet(db, keys, "Launch/intro", "6.5s");

      expect(kind, StudioKind.hold, reason: "a stage key sets a hold");
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(store.times.holds, {
        "Launch/intro": const Duration(milliseconds: 6500),
      }, reason: "the hold should be written through the store");
      expect(
        File(conflictsFileOf(db)).existsSync(),
        isFalse,
        reason: "setting the key resolves its conflict",
      );
      expect(
        () => studioSet(db, keys, "Launch/intro", "soon"),
        throwsA(isA<FormatException>()),
        reason: "a duration must read as one",
      );
    });

    test("unset", () {
      studioSet(db, keys, "Launch/fall/bounce/drop", "300ms");
      expect(
        studioUnset(db, "Launch/fall/bounce/drop"),
        isTrue,
        reason: "unset should remove the row",
      );
      expect(
        studioUnset(db, "Launch/fall/bounce/drop"),
        isFalse,
        reason: "a second unset finds nothing",
      );
      final store = StudioStore.open(db);
      addTearDown(store.close);
      expect(store.times, StudioTimes.none, reason: "no rows should be left");
    });
  });

  test("reading a talk's studio file never writes it", () {
    final folder = Directory.systemTemp.createTempSync("studio_read");
    addTearDown(() => folder.deleteSync(recursive: true));
    final talk = Talk(WorkspacePackage("talk", folder.path), "deck");
    final db = File(studioFileOf(talk))..writeAsBytesSync(const []);

    expect(
      readStudio(talk),
      StudioTimes.none,
      reason: "an empty file, such as one git just made, has no times yet",
    );
    expect(
      db.lengthSync(),
      0,
      reason:
          "doctor, generate and deck should never write a schema into a "
          "file git may still be writing",
    );
  });
}
