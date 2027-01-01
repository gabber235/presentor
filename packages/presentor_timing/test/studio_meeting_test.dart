import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioSound _sound(String letter, {int seconds = 5}) => StudioSound(
  hash: letter * 64,
  name: "sound $letter",
  format: "wav",
  length: seconds.seconds,
);

final _bell = StudioClip(
  id: "bell",
  track: ClipTrack.sound,
  key: "One/start",
  sound: TalkSound(_sound("a")),
);

final _hold = StudioSetting.hold.on("One/start");
final _size = StudioSetting.knob.on("size");
final _path = StudioSetting.knob.on("path");

const _code = <String, Object?>{"pier": 1, "harbour": 1};

StudioRows _with(List<RowEdit> edits, [StudioRows? rows]) =>
    (rows ?? StudioRows(const {})).apply(StudioChange(edits)).rows;

RowEdit _field(StudioClip clip, ClipField field) =>
    RowEdit.clipFields(clip, {field});

RowEdit _parts(Map<String, Object?>? parts) =>
    RowEdit.cell(_path, parts, parts: const SettingParts(_code));

/// As [_parts], of a talk where the harbour cannot come before the pier.
RowEdit _ordered(Map<String, Object?>? parts) => RowEdit.cell(
  _path,
  parts,
  parts: const SettingParts(_code, rule: _InOrder()),
);

class _InOrder extends PartsRule {
  const _InOrder();

  @override
  ({Map<String, Object?> ours, Map<String, Object?> theirs}) meet(
    Map<String, Object?> was,
    Map<String, Object?> ours,
    Map<String, Object?> theirs,
  ) {
    final met = super.meet(was, ours, theirs);
    bool isInOrder(Map<String, Object?> parts) =>
        (parts["pier"]! as int) <= (parts["harbour"]! as int);
    return isInOrder(met.ours) && isInOrder(met.theirs)
        ? met
        : (ours: ours, theirs: theirs);
  }
}

/// Each version there is to choose of the one conflict of these rows, a
/// setting by its value.
extension on StudioRows {
  List<Object?> get versions => [
    for (final version in conflicts.single.versions)
      if (version case {"value": final value} when version.length == 3)
        value
      else
        version,
  ];
}

void main() {
  /// What [mine], made from [seen], leaves of a file where [theirs] was written
  /// meanwhile. The undo of it has to bring back that file and a redo has to
  /// do all of it again.
  StudioApplied meet({
    required StudioRows seen,
    required List<RowEdit> theirs,
    required List<RowEdit> mine,
  }) {
    final held = _with(theirs, seen);
    final applied = held.apply(StudioChange(mine).seenIn(seen));
    final undone = applied.rows.apply(applied.undo);
    expect(
      undone.rows,
      held,
      reason: "An undo should bring back the file from before",
    );
    expect(
      undone.rows.apply(undone.undo).rows,
      applied.rows,
      reason: "A redo should do all of it again",
    );
    return applied;
  }

  test("a value written over one nobody saw keeps both", () {
    final applied = meet(
      seen: _with([RowEdit.cell(_hold, 1.seconds)]),
      theirs: [RowEdit.cell(_hold, 2.seconds)],
      mine: [RowEdit.cell(_hold, 3.seconds)],
    );
    expect(
      applied.rows.layer.settings.cells[_hold],
      3.seconds,
      reason: "What was made should be in use",
    );
    expect(applied.rows.versions, [
      RowEdit.cellWas(_hold, 3.seconds).row![SettingField.value.columnName],
      RowEdit.cellWas(_hold, 2.seconds).row![SettingField.value.columnName],
    ], reason: "Both should be there to choose");
  });

  test("a version chosen before another choice opened is kept", () {
    const base = Versions(1000, open: [1000, 4000, 2000]);
    const chosenAgain = Versions(4000, open: [4000, 2000]);
    for (final base in [
      base,
      const Versions("a mark", open: [1000, 4000, 2000]),
    ]) {
      expect(
        Versions.meet(
          base,
          const Versions(1000),
          chosenAgain,
          unknown: (version) => version == "a mark",
        ).open,
        unorderedEquals([1000, 4000]),
        reason: "Each side chose another one, so both are there to choose",
      );
      expect(
        Versions.meet(
          base,
          chosenAgain,
          const Versions(1000),
          unknown: (version) => version == "a mark",
        ).open,
        unorderedEquals([1000, 4000]),
        reason: "Whichever side is ours",
      );
    }
    expect(
      Versions.meet(
        base,
        const Versions(4000),
        const Versions(1000, open: [1000, 4000, 2000, 3000]),
      ).open,
      unorderedEquals([4000, 3000]),
      reason: "Who only got one more to choose did not choose 1000",
    );
  });

  test("a value nobody else changed is written without a choice", () {
    final seen = _with([RowEdit.cell(_hold, 1.seconds)]);
    final applied = meet(
      seen: seen,
      theirs: [RowEdit.cell(_size, 4)],
      mine: [RowEdit.cell(_hold, 3.seconds)],
    );
    expect(applied.rows.conflicts, isEmpty, reason: "Nothing was lost");
    expect(applied.rows.layer.settings.cells, {
      _hold: 3.seconds,
      _size: 4,
    }, reason: "Both changes should be there");
  });

  test("an edit that changes nothing leaves what someone else wrote", () {
    final applied = meet(
      seen: _with([RowEdit.cell(_hold, 1.seconds)]),
      theirs: [RowEdit.cell(_hold, 2.seconds)],
      mine: [RowEdit.cell(_hold, 1.seconds)],
    );
    expect(
      (applied.rows.layer.settings.cells[_hold], applied.undo.isEmpty),
      (2.seconds, true),
      reason: "There is only one change, so nothing to choose or to undo",
    );
  });

  test("the same number written in two ways is one version", () {
    final applied = meet(
      seen: StudioRows(const {}),
      theirs: [RowEdit.cell(_size, 42)],
      mine: [RowEdit.cell(_size, 42.0)],
    );
    expect(applied.rows.conflicts, isEmpty, reason: "42 is 42");
  });

  test("a value that was reset meanwhile can be the default again", () {
    final applied = meet(
      seen: _with([RowEdit.cell(_size, 1)]),
      theirs: [RowEdit.cell(_size, null)],
      mine: [RowEdit.cell(_size, 3)],
    );
    expect(
      applied.rows.conflicts.single.versions.last,
      isNull,
      reason: "Going back to the default is what someone else chose",
    );
  });

  test("a third value stays beside the two there were to choose from", () {
    final held = _with([RowEdit.cell(_size, 1)]);
    final asked = held
        .apply(
          StudioChange([RowEdit.cell(_size, 2)]).seenIn(StudioRows(const {})),
        )
        .rows;
    final applied = meet(
      seen: asked,
      theirs: [RowEdit.cell(_size, 3)],
      mine: [RowEdit.cell(_size, 4)],
    );
    expect(
      applied.rows.versions,
      unorderedEquals(["4", "3", "2", "1"]),
      reason: "Nobody chose about any of them",
    );
  });

  group("a sound", () {
    final seen = _with([RowEdit.clip("bell", _bell)]);

    test("keeps two changes that go together", () {
      final applied = meet(
        seen: seen,
        theirs: [_field(_bell.copyWith(gain: -6), ClipField.gain)],
        mine: [_field(_bell.copyWith(offset: 300.ms), ClipField.offset)],
      );
      final clip = applied.rows.layer.clips.single;
      expect(
        (clip.gain, clip.offset, applied.rows.conflicts.length),
        (-6.0, 300.ms, 0),
        reason: "They are about something else",
      );
    });

    test("asks only about the value both changed", () {
      final applied = meet(
        seen: seen,
        theirs: [
          _field(_bell.copyWith(gain: -6), ClipField.gain),
          _field(_bell.copyWith(offset: 100.ms), ClipField.offset),
        ],
        mine: [_field(_bell.copyWith(offset: 300.ms), ClipField.offset)],
      );
      expect(
        (applied.rows.conflicts.single.column, applied.rows.versions.length),
        (ClipField.offset.columnName, 2),
        reason: "The volume is not in question",
      );
      expect(
        applied.rows.layer.clips.single.gain,
        -6.0,
        reason: "The volume should be the new one",
      );
    });

    test("that was removed meanwhile is asked about as a whole", () {
      final applied = meet(
        seen: seen,
        theirs: [
          const RowEdit(StudioTable.clips, ["bell"], null),
        ],
        mine: [_field(_bell.copyWith(offset: 300.ms), ClipField.offset)],
      );
      expect(
        applied.rows.layer.clips.single.offset,
        300.ms,
        reason: "What was made should be in use",
      );
      expect(
        applied.rows.versions.last,
        isNull,
        reason: "Without it should be there to choose",
      );
    });

    test("that is removed while someone changes it can come back", () {
      final applied = meet(
        seen: seen,
        theirs: [_field(_bell.copyWith(gain: -6), ClipField.gain)],
        mine: [
          const RowEdit(StudioTable.clips, ["bell"], null),
        ],
      );
      expect(applied.rows.layer.clips, isEmpty, reason: "It was removed");
      expect(
        (applied.rows.versions.last! as Map)[ClipField.gain.columnName],
        -6.0,
        reason: "The new volume should be there to choose",
      );
    });

    test("that is open to choose as a whole is undone as a whole", () {
      final open = meet(
        seen: seen,
        theirs: [
          const RowEdit(StudioTable.clips, ["bell"], null),
        ],
        mine: [_field(_bell.copyWith(offset: 300.ms), ClipField.offset)],
      ).rows;
      final applied = meet(
        seen: open,
        theirs: [
          _field(_bell.copyWith(gain: -6), ClipField.gain),
          _field(_bell.copyWith(cutOut: () => 3.seconds), ClipField.cutOut),
        ],
        mine: [
          _field(_bell.copyWith(cutOut: () => 4.seconds), ClipField.cutOut),
        ],
      );
      expect(
        [
          for (final version in applied.rows.versions)
            if (version case {"gain_db": final gain, "out_ms": final out})
              (gain, out)
            else
              version,
        ],
        containsAll([(0.0, 4000), (-6.0, 3000), null]),
        reason: "Every version should be there to choose",
      );
    });

    test("whose cut does not fit the new sound is asked about as a whole", () {
      final applied = meet(
        seen: seen,
        theirs: [
          _field(
            _bell.copyWith(sound: TalkSound(_sound("b", seconds: 2))),
            ClipField.sound,
          ),
        ],
        mine: [
          _field(_bell.copyWith(cutOut: () => 4.seconds), ClipField.cutOut),
        ],
      );
      expect(
        applied.rows.unread,
        isEmpty,
        reason: "A cut at 4 seconds does not fit a sound of 2",
      );
      expect(
        [for (final row in applied.rows.versions) (row! as Map)["out_ms"]],
        [4000, null],
        reason: "Each version should be a whole sound that plays",
      );
    });

    test("comes back with the sound it plays when that was cleared away", () {
      final held = _with([
        const RowEdit(StudioTable.clips, ["bell"], null),
      ], seen);
      final cleared = _with([
        RowEdit(StudioTable.sounds, [_sound("a").hash], null),
      ], held);
      final applied = cleared.apply(
        StudioChange([
          _field(_bell.copyWith(gain: -6), ClipField.gain),
        ]).seenIn(seen),
      );
      expect(
        (applied.rows.layer.clips.single.gain, applied.rows.unread.length),
        (-6.0, 0),
        reason: "The edit should bring its sound",
      );
    });
  });

  group("a setting of parts", () {
    final seen = _with([
      _parts({"pier": 2, "harbour": 3}),
    ]);

    test("keeps two changes of different parts", () {
      final applied = meet(
        seen: seen,
        theirs: [
          _parts({"pier": 2, "harbour": 7}),
        ],
        mine: [
          _parts({"pier": 5, "harbour": 3}),
        ],
      );
      expect(applied.rows.conflicts, isEmpty, reason: "Nothing was lost");
      expect(applied.rows.layer.settings.cells[_path], {
        "pier": 5,
        "harbour": 7,
      }, reason: "Both changes should be there");
    });

    test("is back to the code when both put their part back", () {
      final applied = meet(
        seen: seen,
        theirs: [
          _parts({"pier": 2, "harbour": 1}),
        ],
        mine: [
          _parts({"pier": 1, "harbour": 3}),
        ],
      );
      expect(
        applied.rows.rowsOf(StudioTable.settings),
        isEmpty,
        reason: "The code says the same",
      );
    });

    test("asks about the same part with the other parts in both", () {
      final applied = meet(
        seen: seen,
        theirs: [
          _parts({"pier": 9, "harbour": 7}),
        ],
        mine: [
          _parts({"pier": 5, "harbour": 3}),
        ],
      );
      expect(
        [
          for (final version in applied.rows.versions)
            StudioValue.json.load(version),
        ],
        [
          {"pier": 5, "harbour": 7},
          {"pier": 9, "harbour": 7},
        ],
        reason: "Only the pier is in question",
      );
    });

    test("asks about two parts that are in the way of each other", () {
      final applied = meet(
        seen: _with([
          _ordered({"pier": 2, "harbour": 4}),
        ]),
        theirs: [
          _ordered({"pier": 2, "harbour": 3}),
        ],
        mine: [
          _ordered({"pier": 4, "harbour": 4}),
        ],
      );
      expect(
        [
          for (final version in applied.rows.versions)
            StudioValue.json.load(version),
        ],
        [
          {"pier": 4, "harbour": 4},
          {"pier": 2, "harbour": 3},
        ],
        reason: "Each should find what they made, and nothing in between",
      );
      final fits = meet(
        seen: _with([
          _ordered({"pier": 2, "harbour": 4}),
        ]),
        theirs: [
          _ordered({"pier": 2, "harbour": 5}),
        ],
        mine: [
          _ordered({"pier": 4, "harbour": 4}),
        ],
      );
      expect(
        fits.rows.conflicts,
        isEmpty,
        reason: "Two changes that go together are no question",
      );
    });

    test("keeps a part that someone sets to nothing", () {
      final before = _with([
        _parts({"pier": 2, "harbour": 3}),
      ]);
      for (final (mine, theirs) in [
        ({"pier": null, "harbour": 3}, {"pier": 2, "harbour": 4}),
        ({"pier": 2, "harbour": 4}, {"pier": null, "harbour": 3}),
      ]) {
        final applied = meet(
          seen: before,
          theirs: [_parts(theirs)],
          mine: [_parts(mine)],
        );
        expect(applied.rows.layer.settings.cells[_path], {
          "pier": null,
          "harbour": 4,
        }, reason: "Nothing is a value too, and nobody else changed the pier");
        expect(
          applied.rows.conflicts,
          isEmpty,
          reason: "Each changed another part",
        );
      }
    });

    test("asks about a part that one sets to nothing and one to a value", () {
      final applied = meet(
        seen: _with([
          _parts({"pier": 2, "harbour": 3}),
        ]),
        theirs: [
          _parts({"pier": 9, "harbour": 3}),
        ],
        mine: [
          _parts({"pier": null, "harbour": 3}),
        ],
      );
      expect(
        [
          for (final version in applied.rows.versions)
            StudioValue.json.load(version),
        ],
        [
          {"pier": null, "harbour": 3},
          {"pier": 9, "harbour": 3},
        ],
        reason: "Nothing and 9 are two different answers",
      );
    });

    test("tells a part set to nothing from one that is taken out", () {
      final applied = meet(
        seen: _with([
          _parts({"pier": 2, "harbour": 3}),
        ]),
        theirs: [
          _parts({"harbour": 3}),
        ],
        mine: [
          _parts({"pier": null, "harbour": 3}),
        ],
      );
      expect(
        applied.rows.conflicts,
        hasLength(1),
        reason: "The code fills in the one and not the other",
      );
    });

    test("is undone by its own part", () {
      final applied = seen.apply(
        StudioChange([
          _parts({"pier": 5, "harbour": 3}),
        ]).seenIn(seen),
      );
      final later = _with([
        _parts({"pier": 5, "harbour": 8}),
      ], applied.rows);
      final undone = later.apply(applied.undo);
      expect(undone.rows.layer.settings.cells[_path], {
        "pier": 2,
        "harbour": 8,
      }, reason: "The harbour was changed by someone else since");

      final again = _with([
        _parts({"pier": 6, "harbour": 3}),
      ], applied.rows);
      expect(
        (
          again.apply(applied.undo).rows,
          again.apply(applied.undo).skipped.edits.length,
        ),
        (again, 1),
        reason: "An undo never writes over what someone else made of its part",
      );
    });
  });
}
