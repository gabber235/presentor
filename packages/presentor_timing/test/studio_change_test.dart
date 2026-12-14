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
    final unset = both.outside(const StudioChange(unsetKeys: {"Deck/intro"}));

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
}
