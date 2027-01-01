import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

final _sound = StudioSound(
  hash: "a" * 64,
  name: "bell",
  format: "wav",
  length: 5.seconds,
);

StudioClip _clip(String id, {String key = "One/start", double gain = 0}) =>
    StudioClip(
      id: id,
      track: ClipTrack.sound,
      key: key,
      sound: TalkSound(_sound),
      gain: gain,
    );

StudioConflict _on(String? column, {Object? ours, Object? theirs}) =>
    StudioConflict(
      table: StudioTable.clips.name,
      key: const ["bell"],
      column: column,
      base: null,
      ours: ours,
      theirs: theirs,
    );

extension on StudioRows {
  /// Every row by its key, in any order.
  Map<String, Map<String, Object?>> get byKey => {
    for (final table in <StudioTable>[
      StudioTable.sounds,
      StudioTable.clips,
      StudioTable.conflicts,
    ])
      for (final row in rowsOf(table)) "${table.name} ${table.keyOf(row)}": row,
  };
}

void main() {
  final bell = _clip("bell").toRow();
  final whether = _on(null, ours: bell, theirs: null);
  final loudness = _on(ClipField.gain.columnName, ours: 0.0, theirs: -6.0);

  /// A bell with an echo that follows it, where a merge left open whether the
  /// bell stays and how loud it is.
  StudioRows merged() => StudioRows({
    StudioTable.sounds.name: [_sound.toRow()],
    StudioTable.clips.name: [
      bell,
      _clip("echo", key: StudioClip.attachedTo("bell")).toRow(),
    ],
    StudioTable.conflicts.name: [whether.toRow(), loudness.toRow()],
  });
  StudioChange edit(StudioClip clip, ClipField field) => StudioChange([
    RowEdit.clipFields(clip, {field}),
  ]);
  final elsewhere = edit(_clip("echo", key: "Two/start"), ClipField.key);

  test("a choice is made as a whole or not at all", () {
    final seen = merged();
    final since = seen.apply(elsewhere).rows;

    final made = since.apply(whether.taking(null, rows: seen));

    expect(
      made.rows.byKey,
      since.byKey,
      reason: "the echo went elsewhere, so removing the bell is another step",
    );
    expect(made.skipped.isEmpty, isFalse, reason: "it should say so");
  });

  test("the undo of a choice is made as a whole or not at all", () {
    final seen = merged();
    final chosen = seen.apply(whether.taking(null, rows: seen));
    expect(
      chosen.rows.conflicts,
      isEmpty,
      reason: "without a bell there is nothing left to choose",
    );
    expect(
      chosen.rows.apply(chosen.undo).rows.byKey,
      seen.byKey,
      reason: "undo should bring back the bell and both choices",
    );

    final since = chosen.rows.apply(elsewhere).rows;
    expect(
      since.apply(chosen.undo).rows.byKey,
      since.byKey,
      reason: "the echo cannot follow the bell again, so nothing goes back",
    );
  });

  test("a choice about something that is not open any more writes nothing", () {
    final seen = merged();
    final settled = seen.apply(loudness.keepingIn(seen)).rows;

    final late = settled.apply(loudness.taking(-6.0, rows: seen));

    expect(
      late.rows.byKey,
      settled.byKey,
      reason: "someone else chose the same value to stay",
    );
  });

  test("an undo puts nothing over what is open there now", () {
    final seen = merged();
    final chosen = seen.apply(loudness.keepingIn(seen));
    final other = _on(ClipField.gain.columnName, ours: 0.0, theirs: -9.0);
    final again = StudioRows({
      for (final table in <StudioTable>[StudioTable.sounds, StudioTable.clips])
        table.name: chosen.rows.rowsOf(table),
      StudioTable.conflicts.name: [whether.toRow(), other.toRow()],
    });

    expect(
      again.apply(chosen.undo).rows.byKey,
      again.byKey,
      reason: "the -9 was never chosen about",
    );
  });

  test("a film says how many choices are still open", () {
    final open = [
      for (final clip in ["bell", "horn", "drum"])
        StudioConflict(
          table: StudioTable.clips.name,
          key: [clip],
          column: ClipField.gain.columnName,
          base: 0.0,
          ours: -6.0,
          theirs: -9.0,
        ),
    ];

    expect(
      [for (var count = 0; count <= 3; count++) open.take(count).filmNote],
      [
        null,
        "1 choice left in this talk. The video uses the current version.",
        "2 choices left in this talk. The video uses the current versions.",
        "3 choices left in this talk. The video uses the current versions.",
      ],
      reason: "it should read as a sentence, and say nothing without any",
    );
  });
}
