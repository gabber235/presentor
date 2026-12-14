import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_git.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioClip _clip(String id, String key, {double gain = 0}) => StudioClip(
  id: id,
  track: ClipTrack.sound,
  file: "audio/$id.wav",
  key: key,
  length: 500.ms,
  gain: gain,
);

void main() {
  late Directory folder;
  String at(String name) => p.join(folder.path, name);

  setUp(() => folder = Directory.systemTemp.createTempSync("clips_git"));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Makes base, ours and theirs as studio files holding [base] clips,
  /// then runs [ours] and [theirs] on their copies.
  void sides(
    List<StudioClip> base,
    void Function(StudioStore store) ours,
    void Function(StudioStore store) theirs,
  ) {
    StudioStore.create(at("base.db"))
      ..putClips(base)
      ..close();
    File(at("base.db")).copySync(at("ours.db"));
    File(at("base.db")).copySync(at("theirs.db"));
    for (final (side, change) in [("ours.db", ours), ("theirs.db", theirs)]) {
      final store = StudioStore.open(at(side));
      try {
        change(store);
      } finally {
        store.close();
      }
    }
  }

  test("clips merge by row and by column, conflicts as cells", () {
    final intro = _clip("intro", "Launch/intro");
    final tick = _clip("tick", "Launch/fall/bounce/drop");
    sides(
      [intro, tick],
      (store) => store.putClips([
        intro.copyWith(gain: -6),
        tick.copyWith(gain: -3),
        _clip("whoosh", "Launch/fall"),
      ]),
      (store) => store.putClips([
        intro.copyWith(offset: 400.ms),
        tick.copyWith(gain: -9),
      ]),
    );

    final conflicts = mergeStudio(
      base: at("base.db"),
      ours: at("ours.db"),
      theirs: at("theirs.db"),
    );

    final merged = StudioStore.read(at("ours.db"), (store) => store.clips);
    expect(
      merged.firstWhere((clip) => clip.id == "intro"),
      intro.copyWith(gain: -6, offset: 400.ms),
      reason: "changes to different values of one clip should both land",
    );
    expect(
      merged.map((clip) => clip.id),
      contains("whoosh"),
      reason: "a clip added on one side should be added",
    );
    expect(
      [for (final conflict in conflicts) (conflict.key, conflict.setting)],
      [("tick", "clips.gain_db")],
      reason: "two gains for one clip should be one conflict on that cell",
    );
    final commands = studioConflictCommands(
      "intro",
      "talks/intro/studio.db",
      conflicts.single,
    );
    expect(
      commands.takeTheirs,
      "presentor studio clip set intro tick gain=-9dB",
      reason: "taking their side should set their gain on that clip",
    );
    expect(
      commands.keepOurs,
      "presentor studio clip set intro tick gain=-3dB",
      reason: "keeping ours should write our gain again, which resolves it",
    );
  });

  test("a clip removed on one side and changed on the other", () {
    final tick = _clip("tick", "Launch/fall/bounce/drop");
    sides(
      [tick],
      (store) => store.removeClips(["tick"]),
      (store) => store.putClips([tick.copyWith(gain: -9)]),
    );

    final conflicts = mergeStudio(
      base: at("base.db"),
      ours: at("ours.db"),
      theirs: at("theirs.db"),
    );

    expect(
      [for (final conflict in conflicts) (conflict.key, conflict.setting)],
      [("tick", "clips")],
      reason: "a removal against a change should be one conflict on the clip",
    );
    final commands = studioConflictCommands(
      "intro",
      "talks/intro/studio.db",
      conflicts.single,
    );
    expect(
      commands.keepOurs,
      "presentor studio clip rm intro tick",
      reason: "keeping our removal should remove the clip",
    );
    expect(
      commands.takeTheirs,
      contains("sqlite3"),
      reason: "bringing back a removed clip needs a hand, and says how",
    );
  });
}
