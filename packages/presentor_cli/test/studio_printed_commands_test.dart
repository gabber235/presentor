@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

import "command_line_files.dart";

final _tick = StudioSound(
  hash: "a" * 64,
  name: "tick",
  format: "wav",
  length: 2.seconds,
);
final _tock = StudioSound(
  hash: "b" * 64,
  name: "tock",
  format: "wav",
  length: 2.seconds,
);

StudioClip _clip(String id, {String key = "Launch/intro", double gain = 0}) =>
    StudioClip(
      id: id,
      track: ClipTrack.sound,
      key: key,
      sound: TalkSound(_tick),
      gain: gain,
    );

StudioClip _pick(StudioSound sound, {double gain = 0}) => StudioClip(
  track: ClipTrack.pick,
  key: "Launch/intro/rise",
  sound: PinnedSound(sound.hash),
  gain: gain,
);

StudioNote _note(String id, {String? text}) =>
    StudioNote(id: id, key: "Launch/intro", text: text);

StudioConflict _on(
  StudioTable table,
  List<Object?> key,
  List<Object?> versions, {
  StudioColumn? column,
}) => StudioConflict.between(
  versions,
  table: table.name,
  key: key,
  base: null,
  column: column?.columnName,
);

StudioConflict _setting(
  StudioSetting setting,
  String key,
  List<Object?> versions,
) => _on(
  StudioTable.settings,
  [key, setting.name],
  versions,
  column: SettingField.value,
);

Map<String, Object?> _settingRow(StudioSetting setting, String key, int value) {
  final [first, second] = [key, setting.name];
  return {"key": first, "setting": second, "value": value};
}

/// What a play of the talk reaches, as a headless run reports it.
/// What looking at the talk reports when nothing is wrong but its studio file.
const _checked = {
  "names": <Object?>[],
  "places": <String, Object?>{},
  "stages": <Object?>[],
  "words": <Object?>[],
  "sheets": <Object?>[],
  "timeline": {..._timeline, "namedSounds": <Object?>[]},
};

const _timeline = {
  "slides": [
    {
      "stages": [
        {
          "key": "Launch/intro",
          "beats": [
            {"key": "Launch/intro/rise", "marks": <Object?>[]},
          ],
        },
      ],
    },
  ],
  "kinds": {
    "Launch/intro/rise": {"name": "hit"},
  },
  "unreached": <String, Object?>{},
  "unreachedClips": <Object?>[],
};

/// What a merge can leave open, each with what the file holds beside it and
/// what was written over that since.
final Map<
  String,
  ({List<RowEdit> held, StudioConflict open, List<RowEdit> since})
>
_kinds = {
  "a time": (
    held: [RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 1.seconds)],
    open: _setting(StudioSetting.hold, "Launch/intro", [1000, 2000, 3000]),
    since: [RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 5.seconds)],
  ),
  "a time of a stage that is gone": (
    held: [RowEdit.cell(StudioSetting.hold.on("Old/intro"), 1.seconds)],
    open: _setting(StudioSetting.hold, "Old/intro", [1000, 2000]),
    since: [RowEdit.cell(StudioSetting.hold.on("Old/intro"), 5.seconds)],
  ),
  "a time one side took away": (
    held: [RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 1.seconds)],
    open: _on(
      StudioTable.settings,
      ["Launch/intro", "hold"],
      [_settingRow(StudioSetting.hold, "Launch/intro", 1000), null],
    ),
    since: [RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 5.seconds)],
  ),
  "a setting of the talk": (
    held: [RowEdit.cell(StudioSetting.knob.on("title"), "Dive")],
    open: _setting(StudioSetting.knob, "title", [
      '"Dive"',
      jsonEncode("It's \"\$HOME\"\nand `date`"),
      '{"x":4.5,"y":[true,null]}',
      '"40"',
    ]),
    since: [RowEdit.cell(StudioSetting.knob.on("title"), "Dove")],
  ),
  "the volume of a clip": (
    held: [RowEdit.clip("tick", _clip("tick", gain: -6))],
    open: _on(
      StudioTable.clips,
      ["tick"],
      [-6.0, -9.5, 1.0],
      column: ClipField.gain,
    ),
    since: [RowEdit.clip("tick", _clip("tick", gain: -1))],
  ),
  "the volume of a clip that was removed since": (
    held: [RowEdit.clip("tick", _clip("tick", gain: -6))],
    open: _on(
      StudioTable.clips,
      ["tick"],
      [-6.0, -9.5],
      column: ClipField.gain,
    ),
    since: [RowEdit.clip("tick", null)],
  ),
  "where a clip plays, on a stage that is gone": (
    held: [RowEdit.clip("tick", _clip("tick"))],
    open: _on(
      StudioTable.clips,
      ["tick"],
      ["Launch/intro", "Old/intro"],
      column: ClipField.key,
    ),
    since: [RowEdit.clip("tick", _clip("tick", key: "Launch/intro/rise"))],
  ),
  "a clip one side took away": (
    held: [RowEdit.clip("tick", _clip("tick", gain: -6))],
    open: _on(
      StudioTable.clips,
      ["tick"],
      [_clip("tick", gain: -6).toRow(), null, _clip("tick", gain: -9).toRow()],
    ),
    since: [RowEdit.clip("tick", _clip("tick", gain: -1))],
  ),
  "the sound of a pick": (
    held: [RowEdit.clip("Launch/intro/rise", _pick(_tick))],
    open: _on(
      StudioTable.clips,
      ["Launch/intro/rise"],
      [_tick.hash, _tock.hash, null],
      column: ClipField.sound,
    ),
    since: [RowEdit.clip("Launch/intro/rise", _pick(_tock))],
  ),
  "a whole pick": (
    held: [RowEdit.clip("Launch/intro/rise", _pick(_tick, gain: -6))],
    open: _on(
      StudioTable.clips,
      ["Launch/intro/rise"],
      [_pick(_tick, gain: -6).toRow(), _pick(_tock, gain: -9).toRow(), null],
    ),
    since: [RowEdit.clip("Launch/intro/rise", _pick(_tock, gain: -1))],
  ),
  "the text of a note": (
    held: [
      RowEdit(StudioTable.notes, ["1"], _note("1", text: "a").toRow()),
    ],
    open: _on(
      StudioTable.notes,
      ["1"],
      ["a", "softer\n\"please\" = \$5 'now'", null, "auto"],
      column: NoteField.text,
    ),
    since: [
      RowEdit(StudioTable.notes, ["1"], _note("1", text: "b").toRow()),
    ],
  ),
  "a note both sides took away or changed": (
    held: [
      RowEdit(StudioTable.notes, ["1"], null),
    ],
    open: _on(
      StudioTable.notes,
      ["1"],
      [null, _note("1", text: "softer").toRow()],
    ),
    since: [
      RowEdit(StudioTable.notes, ["1"], _note("1", text: "b").toRow()),
    ],
  ),
};

void main() {
  late CommandLine presentor;
  late Directory scratch;
  late String made;

  setUpAll(() async {
    presentor = await CommandLine.build();
    scratch = Directory(
      Directory.systemTemp
          .createTempSync("printed_commands")
          .resolveSymbolicLinksSync(),
    );
    final result = await presentor.run([
      "create",
      "talks",
    ], folder: scratch.path);
    expect(result.exitCode, 0, reason: "create should work: ${result.stderr}");
    made = p.join(scratch.path, "talks");
    Directory(p.join(made, SoundLibrary.folder)).createSync();
    StudioStore.create(
        p.join(made, SoundLibrary.folder, SoundLibrary.file),
        schema: StudioSchema.library,
      )
      ..apply(
        StudioChange([
          for (final sound in [_tick, _tock])
            RowEdit(StudioTable.sounds, [sound.hash], sound.toRow()),
        ]),
      )
      ..close();
  });
  tearDownAll(() {
    presentor.dispose();
    scratch.deleteSync(recursive: true);
  });

  String fileIn(String folder) =>
      p.join(folder, "talks", "my_talk", StudioStore.file);

  /// A copy of the talks folder whose file holds [kind], with what was written
  /// since when it is [edited].
  String folderWith(String kind, String name, {required bool edited}) {
    final folder = p.join(scratch.path, name);
    Process.runSync("cp", ["-R", made, folder]);
    final (:held, :open, :since) = _kinds[kind]!;
    final store = StudioStore.create(fileIn(folder));
    try {
      store
        ..apply(
          StudioChange([
            for (final sound in [_tick, _tock])
              RowEdit(StudioTable.sounds, [sound.hash], sound.toRow()),
          ]),
        )
        ..apply(StudioChange(held))
        ..apply(
          StudioChange([
            RowEdit(StudioTable.conflicts, open.spot, open.toRow()),
          ]),
        );
      if (edited) store.apply(StudioChange(since));
    } finally {
      store.close();
    }
    return folder;
  }

  StudioRows rowsIn(String folder) =>
      StudioStore.read(fileIn(folder), (store) => store.rows);

  for (final edited in [false, true]) {
    for (final (index, kind) in _kinds.keys.indexed) {
      test("$kind${edited ? ", changed since" : ""}: every printed command "
          "does what it says when it is pasted", () async {
        final name = "${edited ? "since" : "held"}$index";
        final folder = folderWith(kind, name, edited: edited);
        final open = _kinds[kind]!.open;
        final now = open.heldIn(rowsIn(folder));
        final shown = await presentor.paste(
          "presentor check my_talk",
          folder: folder,
          report: _checked,
        );
        expect(
          shown.exitCode,
          1,
          reason: "a choice that is left is a problem\n${shown.stderr}",
        );
        final said = shown.stdout as String;
        String? commandOf(String label) {
          final start = "\n  $label\n    ";
          final at = said.indexOf(start);
          if (at < 0) return null;
          final after = said.substring(at + start.length);
          final end = after.indexOf(RegExp("\n(?:  (?:Use|Replace|Keep) |\n)"));
          final next = after.substring(0, end);
          return next.startsWith(RegExp("presentor|git")) ? next : null;
        }

        final keep = commandOf("Keep current version");
        final commands = <(String, String?, Object?)>[
          (
            "theirs",
            commandOf("Use theirs") ??
                commandOf("Replace the entire file with theirs"),
            open.theirs,
          ),
          (
            "ours",
            said.contains("\n  Use ours\n") ? commandOf("Use ours") : keep,
            open.ours,
          ),
          for (final (at, side) in open.more.indexed)
            ("version ${at + 3}", commandOf("Use ${open.show(side)}"), side),
          if (keep != null) ("the current version", keep, now),
        ];
        await Future.wait([
          for (final (at, (version, command, side)) in commands.indexed)
            if (command != null)
              () async {
                final own = p.join(scratch.path, "${name}_$at");
                Process.runSync("cp", ["-R", folder, own]);
                final result = await presentor.paste(
                  command,
                  folder: own,
                  report: _timeline,
                );
                expect(
                  result.exitCode,
                  0,
                  reason: "$version: $command\n${result.stderr}",
                );
                final rows = rowsIn(own);
                expect(
                  open.heldIn(rows),
                  side,
                  reason: "$command should leave $version in the file",
                );
                expect(
                  rows.conflicts,
                  isEmpty,
                  reason: "$command should settle the choice",
                );
              }(),
        ]);
        expect(
          [
            for (final (version, command, side) in commands)
              if (command == null) (version, side),
          ],
          switch ((kind, edited)) {
            ("the text of a note", _) => [("version 4", "auto")],
            ("the volume of a clip that was removed since", true) => [
              ("theirs", -9.5),
              ("ours", -6.0),
            ],
            _ => isEmpty,
          },
          reason: "only what no command can write should be without one",
        );
      }, timeout: Timeout(2.minutes));
    }
  }
}
