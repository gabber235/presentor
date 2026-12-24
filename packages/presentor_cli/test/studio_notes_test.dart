import "dart:convert";
import "dart:io";
import "dart:math";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/sounds/sounds_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

const _timeline = <String, Object?>{
  "slides": [
    {
      "slide": 1,
      "id": "Launch",
      "stages": [
        {"stage": 1, "key": "Launch/intro", "startMs": 0, "beats": <Object?>[]},
        {
          "stage": 2,
          "key": "Launch/fall",
          "startMs": 4000,
          "beats": [
            {
              "key": "Launch/fall/drop",
              "startMs": 4500,
              "lengthMs": 1000,
              "marks": <Object?>[],
              "clips": [
                {
                  "id": "Launch/fall/drop",
                  "key": "Launch/fall/drop",
                  "track": "pick",
                  "name": "swish",
                  "startMs": 4300,
                  "playsMs": 600,
                },
              ],
            },
          ],
        },
      ],
    },
  ],
  "kinds": {
    "Launch/fall/drop": {"name": "whoosh", "importance": "low"},
  },
  "unreached": <String, Object?>{},
  "unreachedClips": <Object?>[],
};

List<int> _tone(double hertz) => wavOf([
  for (var i = 0; i < 14400; i++)
    (sin(2 * pi * hertz * i / 48000) * 9000).round(),
], rate: 48000);

void main() {
  late Directory root;
  late TalksFolder folder;
  late Talk talk;

  setUp(() async {
    root = Directory.systemTemp.createTempSync("notes_cli");
    writeFiles(
      root.path,
      FolderTemplate(
        talk: "intro",
        framework: PathFramework("/src/presentor"),
      ).files,
    );
    folder = TalksFolder.read(root.path);
    talk = folder.talks.single;
    exitCode = 0;
  });
  tearDown(() {
    exitCode = 0;
    root.deleteSync(recursive: true);
  });

  Future<String> studio(List<String> arguments) async {
    final out = <String>[];
    await IOOverrides.runZoned(
      () => runStudio(
        arguments,
        folder: folder,
        timeline: (_) async {
          final out = Directory(p.join(root.path, "timeline"))..createSync();
          File(
            p.join(out.path, "report.json"),
          ).writeAsStringSync(jsonEncode(_timeline));
          return out;
        },
      ),
      stdout: () => _Lines(out),
      stderr: () => _Lines(out),
    );
    return out.join();
  }

  Future<void> addSound(String name, double hertz) async {
    final file = File(p.join(root.path, "$name.wav"))
      ..writeAsBytesSync(_tone(hertz));
    await IOOverrides.runZoned(
      () => runSounds([
        ...["add", "-", file.path],
        ...["source=own", "license=CC0-1.0", "author=A"],
      ], folder: folder),
      stdout: () => _Lines([]),
    );
  }

  StudioRows rows() => talk.readStudio((store) => store.rows);

  test("notes says where each note is, what it is about and what to look "
      "at", () async {
    await studio([
      ...["note", "put", "intro", "1", "key=Launch/fall/drop"],
      ...["clip=Launch/fall/drop", "text=too sharp"],
    ]);
    await studio([
      ...["note", "put", "intro", "2", "key=Launch/intro", "offset=1500ms"],
      "length=2s",
    ]);

    final said = await studio(["notes", "intro"]);

    expect(
      said,
      stringContainsInOrder([
        "2 open",
        "2  open  00:01.500 to 00:03.500  slide 1 stage 1",
        "1  open  00:04.300  slide 1 stage 2",
        "says: too sharp",
        "about: swish, a whoosh of 0.6s",
        "look: presentor deck shoot intro --slide 1 --stage 2 --at 0.3s",
      ]),
      reason: "the notes should read in the order the talk plays them",
    );
    final json = jsonDecode(await studio(["notes", "intro", "--json"])) as Map;
    expect(
      ((json["notes"] as List).last as Map)["plays"],
      containsPair("name", "swish"),
      reason: "the JSON should name the sound to replace",
    );
  });

  test("an answer goes in place and waits for the presenter, and a done "
      "note is gone", () async {
    await addSound("soft", 300);
    await addSound("dry", 500);
    await studio([
      ...["note", "put", "intro", "1", "key=Launch/fall/drop"],
      "clip=Launch/fall/drop",
    ]);
    await studio([
      ...["note", "put", "intro", "2", "key=Launch/fall/drop"],
      "offset=700ms",
    ]);

    await studio(["note", "offer", "intro", "1", "soft", "dry", "reply=Lower"]);
    await studio(["note", "offer", "intro", "2", "dry"]);

    expect(exitCode, 0, reason: "both answers should be written");
    final library = folder.readLibrary((store) => store.library);
    expect(
      library.groups,
      isEmpty,
      reason: "a sound added under - should be in no group",
    );
    final clips = {for (final clip in rows().layer.clips) clip.id: clip.sound};
    expect(clips["Launch/fall/drop"], isA<PinnedSound>(), reason: "pinned");
    final dry = clips["dry"];
    expect(dry, isA<TalkSound>(), reason: "a missing sound should be added");
    expect(
      File(
        p.join(talk.package.path, (dry! as TalkSound).sound.file),
      ).existsSync(),
      isTrue,
      reason: "the talk should hold the audio of a sound of its own",
    );
    expect(
      await studio(["notes", "intro"]),
      stringContainsInOrder(["to check", "answered: Lower", "soft, dry"]),
      reason: "the list should show what was offered",
    );

    await IOOverrides.runZoned(
      () => runSounds(["prune"], folder: folder),
      stdout: () => _Lines([]),
    );
    expect(
      folder.readLibrary((store) => store.library.sounds),
      hasLength(2),
      reason: "a prune should keep the sounds a note offers",
    );

    await studio(["note", "done", "intro", "1", "2"]);
    expect(rows().notes, isEmpty, reason: "done notes should not stay around");
    expect(
      rows().layer.clips,
      hasLength(2),
      reason: "the sounds of the notes should stay",
    );
  });

  test("setting one field of a note leaves the conflict on another, and a "
      "prune waits for it", () async {
    await addSound("soft", 300);
    await studio([
      ...["note", "put", "intro", "1", "key=Launch/fall"],
      ...["text=ours", "reply=ours"],
    ]);
    final raw = sqlite3.open(talk.studioFile);
    for (final column in ["text", "reply"]) {
      StudioStore.putConflict(
        raw,
        StudioConflict(
          table: StudioTable.notes.name,
          key: const ["1"],
          column: column,
          base: null,
          ours: "ours",
          theirs: "theirs",
        ),
      );
    }
    raw.close();

    await studio(["note", "set", "intro", "1", "text=ours"]);

    expect(
      [
        for (final conflict in talk.readStudio((store) => store.conflicts))
          conflict.column,
      ],
      ["reply"],
      reason: "only the field that was set is decided, even to what it held",
    );

    await IOOverrides.runZoned(
      () => runSounds(["prune"], folder: folder),
      stdout: () => _Lines([]),
      stderr: () => _Lines([]),
    );
    expect(
      folder.readLibrary((store) => store.library.sounds),
      hasLength(1),
      reason: "the other side of the note could offer the sound",
    );
    expect(exitCode, 64, reason: "the prune should say it did not run");
  });

  test("a note or sound that is not there is refused", () async {
    await studio(["note", "put", "intro", "1", "key=Launch/fall"]);

    expect(
      await studio(["note", "done", "intro", "7"]),
      contains("no note 7; its notes are 1"),
      reason: "it should name the notes there are",
    );
    expect(exitCode, 64, reason: "nothing should be written");
    expect(
      await studio(["note", "offer", "intro", "1", "missing"]),
      contains("no sound missing"),
      reason: "only sounds of the library can be offered",
    );
    expect(
      await studio(["note", "set", "intro", "1", "colour=red"]),
      contains("is no value of a note"),
      reason: "an unknown field should be named",
    );
  });
}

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
