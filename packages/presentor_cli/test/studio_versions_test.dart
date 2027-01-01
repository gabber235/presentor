import "dart:io";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

import "studio_repository.dart";
import "studio_test_files.dart";

final _one = StudioSetting.hold.on("One/start");
final _two = StudioSetting.hold.on("Two/start");
final _sound = StudioSound(
  hash: "b" * 64,
  name: "bell",
  format: "wav",
  length: 2.seconds,
);

StudioChange _hold(int seconds, [StudioCell? cell]) =>
    StudioChange([RowEdit.cell(cell ?? _one, seconds.seconds)]);

StudioChange _bell(double? gain) => StudioChange([
  RowEdit.clip(
    "bell",
    gain == null
        ? null
        : StudioClip(
            id: "bell",
            track: ClipTrack.sound,
            key: "Two/start",
            sound: TalkSound(_sound),
            gain: gain,
          ),
  ),
]);

/// What a side of a conflict holds, short: seconds, decibels or nothing.
String _short(Object? side) => switch (side) {
  null => "none",
  final int time => "${time ~/ 1000}",
  final double gain => "${gain.round()}",
  {"value": final int time} => "${time ~/ 1000}",
  {"gain_db": final double gain} => "clip ${gain.round()}",
  final other => "$other",
};

extension on StudioRepository {
  /// What the file holds at [conflict]'s place, and every version open there,
  /// such as `One/start 6 of 6, 8, 9`.
  List<String> get open => [
    for (final conflict in rows.conflicts)
      "${conflict.key.first} ${_short(conflict.heldIn(rows))} of "
          "${conflict.versions.map(_short).join(", ")}",
  ];

  int? get one => switch (rows.layer.settings.cells[_one]) {
    final Duration hold => hold.inSeconds,
    _ => null,
  };

  StudioConflict conflictOn(String? column) =>
      rows.conflicts.singleWhere((conflict) => conflict.column == column);

  /// Writes the choice of [side] for [conflict].
  AppliedChange take(StudioConflict conflict, Object? side) =>
      write((rows) => conflict.taking(side, rows: rows));

  /// Makes main hold 4, the branch `a` 8 and `b` 9, and then main 6.
  void fork() {
    commit(_hold(4));
    branch("a");
    commit(_hold(8));
    branch("b");
    commit(_hold(9));
    on("main");
    commit(_hold(6));
  }

  /// Makes a bell that `louder` sets to -9 and `gone` removes, and that main
  /// then sets to -6.
  void forkBell() {
    commit(_bell(0));
    branch("louder");
    commit(_bell(-9));
    branch("gone");
    commit(_bell(null));
    on("main");
    commit(_bell(-6));
  }
}

void main() {
  late Directory scratch;
  late Map<String, String> installed;
  late StudioRepository repository;

  setUpAll(() {
    scratch = Directory.systemTemp.createTempSync("studio_versions");
    installed = buildPresentor(scratch);
  });
  tearDownAll(() => scratch.deleteSync(recursive: true));
  setUp(() => repository = StudioRepository(installed));
  tearDown(() => repository.delete());

  test("a second merge adds its version to those already open", () {
    repository
      ..fork()
      ..git(["merge", "a"], stops: true)
      ..commit()
      ..git(["merge", "b"], stops: true);

    expect(repository.open, [
      "One/start 6 of 6, 8, 9",
    ], reason: "nobody chose about the 8 yet");
  });

  test("a version two branches have shows once", () {
    repository
      ..fork()
      ..git(["merge", "a"], stops: true)
      ..commit()
      ..branch("c", from: "main~2")
      ..commit(_hold(8))
      ..on("main")
      ..git(["merge", "c"], stops: false);

    expect(repository.open, [
      "One/start 6 of 6, 8",
    ], reason: "the same version is no other one to choose from");
  });

  test("a rebase that goes on without a choice keeps every version", () {
    repository
      ..commit(_hold(4))
      ..branch("mine")
      ..commit(_hold(7))
      ..commit(_hold(8))
      ..on("main")
      ..commit(_hold(6))
      ..on("mine")
      ..git(["rebase", "main"], stops: true)
      ..git(["add", "-A"])
      ..git(["rebase", "--continue"], stops: true);

    expect(repository.open, [
      "One/start 6 of 6, 7, 8",
    ], reason: "going on is no choice about the 7");
  });

  group("a branch with something open", () {
    setUp(() {
      repository
        ..fork()
        ..branch("team")
        ..git(["merge", "a"], stops: true)
        ..commit();
    });

    test("keeps it open where it is merged, and stops the merge", () {
      repository
        ..on("main")
        ..commit(_hold(5, _two))
        ..git(["merge", "team"], stops: true);

      expect(repository.open, [
        "One/start 6 of 6, 8",
      ], reason: "a merge is no choice");
    });

    test("keeps it open where it is rebased", () {
      repository
        ..commit(_hold(7, _two))
        ..on("main")
        ..commit(_hold(5, StudioSetting.hold.on("Three/start")))
        ..on("team")
        ..git(["rebase", "main"], stops: true)
        ..git(["add", "-A"])
        ..git(["rebase", "--continue"]);

      expect(repository.open, [
        "One/start 6 of 6, 8",
      ], reason: "a rebase is no choice");
    });

    test("is settled by a branch that chose, while it left it open", () {
      repository.branch("chose", from: "team");
      final conflict = repository.rows.conflicts.single;
      repository
        ..take(conflict, conflict.theirs)
        ..commit()
        ..on("team")
        ..commit(_hold(5, _two))
        ..git(["merge", "chose"]);

      expect(
        [repository.one, repository.open],
        [8, isEmpty],
        reason: "someone chose about exactly these versions",
      );
    });

    test("is settled by a branch that kept what was in use", () {
      repository.branch("kept", from: "team");
      final conflict = repository.rows.conflicts.single;
      repository
        ..write(conflict.keepingIn)
        ..commit()
        ..on("team")
        ..commit(_hold(5, _two))
        ..git(["merge", "kept"]);

      expect(
        [repository.one, repository.open],
        [6, isEmpty],
        reason: "keeping it is a choice as well, though it changes no value",
      );
    });

    test("is open again where two branches chose differently", () {
      final conflict = repository.rows.conflicts.single;
      repository
        ..branch("kept", from: "team")
        ..write(conflict.keepingIn)
        ..commit()
        ..branch("took", from: "team")
        ..take(conflict, conflict.theirs)
        ..commit()
        ..git(["merge", "kept"], stops: true);

      expect(repository.open, [
        "One/start 8 of 8, 6",
      ], reason: "neither knew of the choice of the other");
    });

    test("keeps the version of a third branch when another chose", () {
      final conflict = repository.rows.conflicts.single;
      repository
        ..branch("chose", from: "team")
        ..take(conflict, conflict.theirs)
        ..commit()
        ..on("team")
        ..git(["merge", "b"], stops: true)
        ..commit()
        ..git(["merge", "chose"], stops: true);

      expect(repository.open, [
        "One/start 8 of 8, 9",
      ], reason: "the choice was between 6 and 8, not about the 9");
    });
  });

  group("one row with a value and the row open", () {
    setUp(() {
      repository
        ..forkBell()
        ..git(["merge", "louder"], stops: true)
        ..commit()
        ..git(["merge", "gone"], stops: true);
      expect(repository.open, [
        "bell clip -6 of clip -6, none",
        "bell -6 of -6, -9",
      ], reason: "the clip and its gain are two choices");
    });

    test("a choice about the value leaves the row open", () {
      repository.take(repository.conflictOn(ClipField.gain.columnName), -9.0);

      expect(repository.open, [
        "bell clip -9 of clip -6, none",
      ], reason: "nobody chose whether the clip stays");
    });

    test("a choice about the row leaves the value open", () {
      final row = repository.conflictOn(null);
      repository.take(row, row.ours);

      expect(repository.open, [
        "bell -6 of -6, -9",
      ], reason: "nobody chose how loud it is");
    });

    test("removing the row ends the choice of its value, until an undo", () {
      final before = repository.open;
      final store = StudioStore.open(repository.file);
      addTearDown(store.close);

      final gone = store.update(
        (held) => repository.conflictOn(null).taking(null, rows: held.rows),
      );
      expect(repository.open, isEmpty, reason: "there is no gain to choose");
      expect(gone.settled, hasLength(2), reason: "both should be said");

      store.apply(gone.undo);
      expect(repository.open, before, reason: "undo should open both again");
    });
  });

  test("branches that crossed do not say what the value was before", () {
    void keep(String name, {required String from, required String merging}) {
      repository
        ..branch(name, from: from)
        ..git(["merge", merging], stops: true)
        ..write((rows) => rows.conflicts.single.keepingIn(rows))
        ..commit();
    }

    repository.fork();
    keep("eight", from: "a", merging: "b");
    keep("nine", from: "b", merging: "a");
    repository.git(["merge", "eight"], stops: true);

    expect(repository.open, [
      "One/start 9 of 9, 8",
    ], reason: "both chose, and chose differently");
    expect(
      repository.rows.conflicts.single.base,
      isNull,
      reason: "they came from two values, so there is none to show as before",
    );
  });

  test("a value someone kept is asked about where the row was removed", () {
    repository
      ..forkBell()
      ..git(["merge", "louder"], stops: true)
      ..commit()
      ..branch("kept")
      ..write(repository.rows.conflicts.single.keepingIn)
      ..commit()
      ..branch("removed", from: "main")
      ..commit(_bell(null))
      ..git(["merge", "kept"], stops: true);

    expect(repository.open, [
      "bell none of none, clip -6",
    ], reason: "someone chose how loud it is, and someone else removed it");
  });

  test("a row that is gone adds no version to a value of it", () {
    void keep() => repository
      ..write(repository.rows.conflicts.single.keepingIn)
      ..commit();

    repository
      ..forkBell()
      ..git(["merge", "louder"], stops: true)
      ..commit()
      ..branch("removed");
    keep();
    repository
      ..commit(_bell(null))
      ..branch("quiet", from: "louder~1")
      ..commit(_bell(-3))
      ..on("main");
    keep();
    repository
      ..git(["merge", "quiet"], stops: true)
      ..commit()
      ..on("removed")
      ..git(["merge", "main"], stops: true);

    expect(repository.open, [
      "bell none of none, clip -6",
      "bell none of -6, -3",
    ], reason: "without the bell it is not set to no volume");
  });

  test("a setting that is removed later is one choice with the values", () {
    repository
      ..fork()
      ..branch("none", from: "main~1")
      ..commit(StudioChange([RowEdit.cell(_one, null)]))
      ..on("main")
      ..git(["merge", "a"], stops: true)
      ..commit()
      ..git(["merge", "none"], stops: true);

    expect(repository.open, [
      "One/start 6 of 6, 8, none",
    ], reason: "a setting is its value, so there is one thing to choose");
  });

  group("a sound only an open version plays", () {
    setUp(() {
      repository
        ..commit(_bell(0))
        ..branch("louder")
        ..commit(_bell(-9))
        ..on("main")
        ..commit(_bell(null))
        ..commit(StudioChange([RowEdit.sound(_sound.hash, null)]))
        ..git(["merge", "louder"], stops: true);
    });

    test("comes back with a merge, so the version can be chosen", () {
      final conflict = repository.rows.conflicts.single;
      repository.take(conflict, conflict.theirs);

      expect(
        repository.rows.layer.clips.single.gain,
        -9,
        reason: "a version that can be seen can be chosen",
      );
    });

    test("stays when sounds are pruned", () {
      final store = StudioStore.open(repository.file);
      addTearDown(store.close);

      final pruned = store.prune(
        (held) => StudioChange([RowEdit.sound(_sound.hash, null)]),
        folder: repository.folder.path,
      );

      expect(
        [pruned, store.unplayed, store.sounds.keys],
        [
          isEmpty,
          isEmpty,
          [_sound.hash],
        ],
        reason: "its audio would be gone when the version is chosen",
      );
    });
  });

  group("undo", () {
    late StudioStore store;

    setUp(() {
      repository
        ..fork()
        ..git(["merge", "a"], stops: true);
      store = StudioStore.open(repository.file);
    });
    tearDown(() => store.close());

    for (final (name, StudioChange Function(StudioConflict, StudioRows) choose)
        in [
          ("taking", (conflict, rows) => conflict.taking(8000, rows: rows)),
          ("keeping", (conflict, rows) => conflict.keepingIn(rows)),
        ]) {
      test("of $name a version opens nothing after the merge was aborted", () {
        final chosen = store.update(
          (held) => choose(held.conflicts.single, held.rows),
        );
        repository.git(["merge", "--abort"]);

        final undone = store.apply(chosen.undo);

        expect(
          [repository.one, repository.open, undone.skipped.isEmpty],
          [6, isEmpty, false],
          reason: "git brought back a file that never had this open",
        );
      }, testOn: "!windows");
    }

    test("and redo beside another writer do all of a choice or none", () {
      final chosen = store.update(
        (held) => held.conflicts.single.taking(8000, rows: held.rows),
      );
      final undone = store.apply(chosen.undo);
      repository.write((_) => _hold(7));

      final redone = store.apply(undone.undo);

      expect(
        [repository.open, redone.skipped.isEmpty],
        [
          ["One/start 7 of 6, 8"],
          false,
        ],
        reason: "the 8 was not written, so it is still to choose",
      );
    });

    test("does not open a choice over one a later merge left", () {
      final chosen = store.update(
        (held) => held.conflicts.single.taking(8000, rows: held.rows),
      );
      repository
        ..commit()
        ..git(["merge", "b"], stops: true);

      store.apply(chosen.undo);

      expect(repository.open, [
        "One/start 8 of 8, 9",
      ], reason: "the 9 would be gone");
    }, testOn: "!windows");
  });

  test("a choice made on what another writer changed since is not saved", () {
    repository
      ..fork()
      ..git(["merge", "a"], stops: true);
    final seen = repository.rows;
    final conflict = seen.conflicts.single;
    repository.write((_) => _hold(7));

    for (final choice in [
      conflict.keepingIn(seen),
      conflict.taking(8000, rows: seen),
    ]) {
      final applied = repository.write((_) => choice);
      expect(
        [repository.open, applied.skipped.isEmpty],
        [
          ["One/start 7 of 6, 8"],
          false,
        ],
        reason: "the person chose beside a 6, and it is a 7 by now",
      );
    }
  });

  test("a file from before versions of later merges opens and merges", () {
    repository
      ..fork()
      ..git(["merge", "a"], stops: true);
    sqlite3.open(repository.file)
      ..execute(
        "ALTER TABLE conflicts DROP COLUMN ${ConflictField.more.columnName}",
      )
      ..close();
    expect(repository.open, [
      "One/start 6 of 6, 8",
    ], reason: "the conflict should read as it was written");

    repository
      ..commit()
      ..git(["merge", "b"], stops: true);

    expect(repository.open, [
      "One/start 6 of 6, 8, 9",
    ], reason: "the merge should bring the file up to date");
  });
}
