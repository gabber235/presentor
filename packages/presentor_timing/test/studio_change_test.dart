import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  test("outside keeps only what the other change does not write", () {
    final hold = StudioSetting.hold.on("Deck/intro");
    final length = StudioSetting.length.on("Deck/orbit");
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Deck/orbit",
      sound: StudioSound(
        hash: "a" * 64,
        name: "tick",
        format: "wav",
        length: 80.ms,
      ),
    );
    final both = StudioChange(
      cells: {hold: 2.seconds, length: 300.ms},
      clips: {"tick": tick},
      cellsWere: {hold: null, length: null},
      clipsWere: {"tick": null},
    );

    final rest = both.outside(StudioChange(cells: {length: 300.ms}));
    final unset = both.outside(StudioChange(unsetKeys: {"Deck/intro"}));

    expect(rest.cells, {
      hold: 2.seconds,
    }, reason: "a cell the other change writes is no outside change");
    expect(rest.clips, {
      "tick": tick,
    }, reason: "a clip the other change does not write stays");
    expect(rest.cellsWere, {
      hold: null,
    }, reason: "what an outside cell was stays with it");
    expect(unset.cells.keys, [
      length,
    ], reason: "unsetting a key covers every cell of that key");
  });

  test("outside covers sounds and kept conflicts as well", () {
    final tick = StudioSound(
      hash: "b" * 64,
      name: "tick",
      format: "wav",
      length: 80.ms,
    );
    const kept = (table: "clips", row: <Object?>["tick"], column: "gain_db");
    const other = (table: "clips", row: <Object?>["bed"], column: null);
    final change = StudioChange(
      sounds: {tick.hash: null},
      keptConflicts: [kept, other],
    );

    final rest = change.outside(
      StudioChange(sounds: {tick.hash: null}, keptConflicts: [kept]),
    );

    expect(
      rest.sounds,
      isEmpty,
      reason: "a sound the other change writes is no outside change",
    );
    expect(rest.keptConflicts, [
      other,
    ], reason: "only the conflict the other change does not keep stays");
  });

  test("a change of some fields of a clip plays onto the clip a layer "
      "holds", () {
    final sound = StudioSound(
      hash: "c" * 64,
      name: "tick",
      format: "wav",
      length: 80.ms,
    );
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Deck/orbit",
      sound: sound,
    );
    final layer = StudioLayer(Overrides.none, [tick.copyWith(gain: -6)]);

    final moved = layer.withChange(
      StudioChange(
        clips: {"tick": tick.copyWith(offset: 30.ms)},
        clipFields: {
          "tick": {ClipField.offset},
        },
      ),
    );

    expect(
      (moved.clips.single.offset, moved.clips.single.gain),
      (30.ms, -6.0),
      reason: "only the offset should change, the gain the layer had stays",
    );
  });
}
