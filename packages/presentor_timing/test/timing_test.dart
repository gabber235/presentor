import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  test("script keys build, match and look up by round", () {
    final beat = ScriptKey.scoped(
      ScriptKey.scoped("Launch", ScriptKey.round("bounce", 2)),
      "drop",
    );
    expect(beat, "Launch/bounce#2/drop", reason: "names join with / and #");
    expect(
      ScriptKey.withoutRounds(beat),
      "Launch/bounce/drop",
      reason: "a key without rounds leaves out every #round",
    );
    expect(
      ScriptKey.lookUp({"Launch/bounce/drop": 1}, beat),
      1,
      reason: "an entry without rounds covers every round",
    );
    expect(
      ScriptKey.lookUp({"Launch/bounce/drop": 1, beat: 2}, beat),
      2,
      reason: "the entry of the round wins over the one without rounds",
    );
    expect(
      () => ScriptKey.check("a/b", "stage name"),
      throwsArgumentError,
      reason: "a name must not hold a separator",
    );
  });

  test("overrides merge, compare by value and look up by key", () {
    final code = Overrides(holds: {"Launch/intro": 2.seconds});
    final studio = Overrides(
      holds: {"Launch/intro": 6.seconds},
      beats: {"Launch/intro/rise": 1400.ms},
    );

    final merged = code.merge(studio);

    expect(
      merged.holdOf("Launch/intro"),
      6.seconds,
      reason: "the merged entries should win",
    );
    expect(
      merged,
      Overrides(
        holds: {"Launch/intro": 6.seconds},
        beats: {"Launch/intro/rise": 1400.ms},
      ),
      reason: "overrides should compare by their entries",
    );
    expect(
      Overrides.none.isEmpty,
      isTrue,
      reason: "no overrides should change nothing",
    );
  });

  test("durations read short", () {
    expect(1500.ms, const Duration(milliseconds: 1500), reason: "ms");
    expect(1.5.seconds, const Duration(milliseconds: 1500), reason: "s");
  });

  test("keys read back by the grammar the builders make them in", () {
    const names = ["Launch", "fall", "a b.c", "x_1", "Ünï", "-"];
    for (final slide in names) {
      for (final stage in names) {
        final stageKey = ScriptKey.scoped(slide, stage);
        final loop = ScriptKey.scoped(stageKey, ScriptKey.round("bounce", 2));
        final actor = ScriptKey.scoped(stageKey, ScriptKey.actor("queue"));
        for (final beat in [
          ScriptKey.scoped(stageKey, "drop"),
          ScriptKey.scoped(loop, "drop"),
          ScriptKey.scoped(actor, ScriptKey.round("drop", 4)),
        ]) {
          final mark = ScriptKey.mark(beat, "hit");
          for (final (key, isMark) in [
            (stageKey, false),
            (beat, false),
            (mark, true),
          ]) {
            expect(ScriptKey.isKey(key), isTrue, reason: '"$key" is a key');
            expect(
              ScriptKey.isMark(key),
              isMark,
              reason: '"$key" should ${isMark ? "" : "not "}be a mark',
            );
          }
        }
      }
    }
    for (final key in [
      "",
      "/Intro",
      "Intro/",
      "Intro//title",
      "Intro/#2",
      "Intro/title#",
      "Intro/title#x",
      "Intro/title#2#3",
      "Intro/title@",
      "Intro/title@a@b",
      "Intro/title@a/b",
      "Intro/@",
      "@",
    ]) {
      expect(ScriptKey.isKey(key), isFalse, reason: '"$key" is no key');
    }
    expect(
      ScriptKey.isMark("Queue/@queue/drop"),
      isFalse,
      reason: "an actor scope is not a mark",
    );
  });
}
