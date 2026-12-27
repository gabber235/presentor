import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

final _sound = StudioSound(
  hash: "c" * 64,
  name: "tick",
  format: "wav",
  length: 80.ms,
);

final _tick = StudioClip(
  id: "tick",
  track: ClipTrack.sound,
  key: "Deck/orbit",
  sound: TalkSound(_sound),
);

/// The rows of a file holding [cells], [clips] with the sounds they play,
/// and [sounds].
StudioRows _rowsOf({
  Map<StudioCell, Object> cells = const {},
  List<StudioClip> clips = const [],
  List<StudioSound> sounds = const [],
}) => StudioRows({
  StudioTable.settings.name: [
    for (final MapEntry(key: cell, :value) in cells.entries)
      ?RowEdit.cellWas(cell, value).row,
  ],
  StudioTable.sounds.name: [
    for (final sound in {
      for (final clip in clips)
        if (clip.sound case TalkSound(:final sound)) sound.hash: sound,
      for (final sound in sounds) sound.hash: sound,
    }.values)
      sound.toRow(),
  ],
  StudioTable.clips.name: [for (final clip in clips) clip.toRow()],
});

/// The keys an edit of [change] writes.
List<List<Object?>> _keys(StudioChange change) => [
  for (final edit in change.edits) edit.key,
];

void main() {
  test("outside keeps only what the other change does not write", () {
    final hold = StudioSetting.hold.on("Deck/intro");
    final length = StudioSetting.length.on("Deck/orbit");
    final both = StudioChange([
      RowEdit.cell(hold, 2.seconds, were: RowEdit.cellWas(hold, null)),
      RowEdit.cell(length, 300.ms, were: RowEdit.cellWas(length, null)),
      RowEdit.clip("tick", _tick, were: (row: null)),
    ]);

    final rest = both.outside(StudioChange([RowEdit.cell(length, 300.ms)]));
    final unset = both.outside(StudioChange([RowEdit.unset("Deck/intro")]));

    expect(
      rest.edits,
      [both.edits.first, both.edits.last],
      reason:
          "a cell the other change writes is no outside change, and a clip "
          "it does not write stays, with what each was",
    );
    expect(_keys(unset), [
      ["Deck/orbit", "length"],
      ["tick"],
    ], reason: "unsetting a key covers every cell of that key");
  });

  test("the rows of a layer are those a file holding it stores", () {
    final hold = StudioSetting.hold.on("Deck/intro");
    final layer = StudioLayer(Overrides({hold: 2.seconds}), [_tick]);

    final rows = StudioRows.of(layer);

    expect(
      rows,
      _rowsOf(cells: {hold: 2.seconds}, clips: [_tick]),
      reason: "the rows should hold the setting, the clip and its sound",
    );
    expect(
      rows.layer,
      layer,
      reason: "the rows should read back as the layer they were made of",
    );
  });

  test("outside covers sounds and kept conflicts as well", () {
    const kept = (table: "clips", row: <Object?>["tick"], column: "gain_db");
    const other = (table: "clips", row: <Object?>["bed"], column: null);
    final change = StudioChange(
      [RowEdit.sound(_sound.hash, null)],
      keptConflicts: [kept, other],
    );

    final rest = change.outside(
      StudioChange([RowEdit.sound(_sound.hash, null)], keptConflicts: [kept]),
    );

    expect(
      rest.edits,
      isEmpty,
      reason: "a sound the other change writes is no outside change",
    );
    expect(rest.keptConflicts, [
      other,
    ], reason: "only the conflict the other change does not keep stays");
  });

  test("a patch of some fields of a clip plays onto the clip the rows "
      "hold", () {
    final rows = _rowsOf(clips: [_tick.copyWith(gain: -6)]);

    final moved = rows
        .apply(
          StudioChange([
            RowEdit.clipFields(_tick.copyWith(offset: 30.ms), {
              ClipField.offset,
            }),
          ]),
        )
        .rows
        .layer;

    expect(
      (moved.clips.single.offset, moved.clips.single.gain),
      (30.ms, -6.0),
      reason: "only the offset should change, the gain the layer had stays",
    );
  });

  test("rows take a change as the file writes it, with its "
      "expectations", () {
    final hold = StudioSetting.hold.on("Deck/orbit");
    final rows = _rowsOf(cells: {hold: 5.seconds}, clips: [_tick]);

    final undone = rows
        .apply(
          StudioChange([
            RowEdit.cell(hold, null, were: RowEdit.cellWas(hold, 3.seconds)),
          ]),
        )
        .rows;

    expect(
      undone,
      rows,
      reason:
          "an undo that expects a hold the layer no longer holds should be "
          "skipped, as the file skips it",
    );
  });

  test("a patch onto a row that does not read is skipped", () {
    final long = StudioSound(
      hash: "d" * 64,
      name: "long",
      format: "wav",
      length: 2.seconds,
    );
    final rows = _rowsOf(clips: [_tick], sounds: [long]);

    final applied = rows.apply(
      StudioChange([
        RowEdit.clipFields(
          _tick.copyWith(sound: TalkSound(long), cutOut: () => 900.ms),
          {ClipField.cutOut},
        ),
      ]),
    );

    expect(
      applied.skipped.edits,
      hasLength(1),
      reason: "a cut past the end of the clip's own sound should be skipped",
    );
    expect(
      applied.writes,
      isEmpty,
      reason: "nothing should be written for a patch that is skipped",
    );
    expect(applied.rows.layer.clips, [
      _tick,
    ], reason: "the clip should stay as it was");
  });

  test("a patch's undo puts back only its columns", () {
    final rows = _rowsOf(clips: [_tick.copyWith(gain: -6)]);
    final nudged = rows.apply(
      StudioChange([
        RowEdit.clipFields(_tick.copyWith(offset: 40.ms), {ClipField.offset}),
      ]),
    );
    final agent = nudged.rows.apply(
      StudioChange([
        RowEdit.clipFields(_tick.copyWith(gain: -9), {ClipField.gain}),
      ]),
    );

    final undone = agent.rows.apply(nudged.undo);

    expect(
      undone.rows.layer.clips.single,
      _tick.copyWith(gain: -9),
      reason: "the undo should put back the offset and keep the agent's gain",
    );
    expect(
      undone.skipped.isEmpty,
      isTrue,
      reason: "nothing the undo wrote was changed by the agent",
    );
  });

  test("one undo gives back what was there before every edit of a change", () {
    final hold = StudioSetting.hold.on("Deck/orbit");
    final length = StudioSetting.length.on("Deck/orbit");
    final changes = {
      "a value set twice where none was": (
        _rowsOf(),
        [RowEdit.cell(hold, 2.seconds), RowEdit.cell(hold, 3.seconds)],
      ),
      "a value changed and then put back to the code with all of its stage": (
        _rowsOf(cells: {hold: 1.seconds, length: 200.ms}),
        [RowEdit.cell(hold, 2.seconds), RowEdit.unset("Deck/orbit")],
      ),
      "a stage put back to the code and then set": (
        _rowsOf(cells: {hold: 1.seconds, length: 200.ms}),
        [RowEdit.unset("Deck/orbit"), RowEdit.cell(hold, 2.seconds)],
      ),
      "two changes of one field and one of another": (
        _rowsOf(clips: [_tick]),
        [
          RowEdit.clipFields(_tick.copyWith(gain: -3), {ClipField.gain}),
          RowEdit.clipFields(_tick.copyWith(offset: 30.ms), {ClipField.offset}),
          RowEdit.clipFields(_tick.copyWith(gain: -6), {ClipField.gain}),
        ],
      ),
      "a field changed and the clip removed": (
        _rowsOf(clips: [_tick]),
        [
          RowEdit.clipFields(_tick.copyWith(gain: -3), {ClipField.gain}),
          RowEdit.clip("tick", null),
        ],
      ),
      "a sound brought in and played": (
        _rowsOf(),
        [RowEdit.sound(_sound.hash, _sound), RowEdit.clip("tick", _tick)],
      ),
    };
    for (final MapEntry(key: what, value: (rows, edits)) in changes.entries) {
      final applied = rows.apply(StudioChange(edits));
      final undone = applied.rows.apply(applied.undo);
      expect(
        (
          undone.rows.layer,
          undone.rows.sounds.length,
          undone.skipped.edits.length,
        ),
        (rows.layer, rows.sounds.length, 0),
        reason: "one undo should leave nothing of $what",
      );
      expect(
        undone.rows.apply(undone.undo).rows.layer,
        applied.rows.layer,
        reason: "one redo should bring all of it back: $what",
      );
    }
  });

  test("an undo leaves a value alone that another process set to one of the "
      "steps in between", () {
    final hold = StudioSetting.hold.on("Deck/orbit");
    final applied = _rowsOf().apply(
      StudioChange([
        RowEdit.cell(hold, 2.seconds),
        RowEdit.cell(hold, 3.seconds),
      ]),
    );
    final elsewhere = applied.rows
        .apply(StudioChange([RowEdit.cell(hold, 2.seconds)]))
        .rows;

    expect(
      elsewhere.apply(applied.undo).rows,
      elsewhere,
      reason: "only what the change left may be undone",
    );
  });

  test("a sound a note keeps is not removed", () {
    final rows = _rowsOf(sounds: [_sound])
        .apply(
          StudioChange([
            RowEdit(
              StudioTable.notes,
              ["1"],
              StudioNote(
                id: "1",
                key: "Deck/orbit",
                sounds: [_sound.hash],
              ).toRow(),
            ),
          ]),
        )
        .rows;

    final applied = rows.apply(
      StudioChange([RowEdit.sound(_sound.hash, null)]),
    );

    expect(
      (applied.rows, applied.skipped.edits.length),
      (rows, 1),
      reason: "the presenter may still choose the sound of the note",
    );
  });
}
