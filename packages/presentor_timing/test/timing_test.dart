import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  test("script keys build and leave out their rounds", () {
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
      () => ScriptKey.check("a/b", "stage name"),
      throwsArgumentError,
      reason: "a name must not hold a separator",
    );
  });

  test("overrides are one map of cells that merge and compare by value", () {
    final code = Overrides({StudioSetting.hold.on("Launch/intro"): 2.seconds});
    final studio = Overrides({
      StudioSetting.hold.on("Launch/intro"): 6.seconds,
      StudioSetting.length.on("Launch/intro/rise"): 1400.ms,
    });

    final merged = code.merge(studio);

    expect(
      merged.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      6.seconds,
      reason: "the cells merged over should win",
    );
    expect(
      merged,
      Overrides({
        StudioSetting.length.on("Launch/intro/rise"): 1400.ms,
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
      }),
      reason: "overrides should compare by their cells, in any order",
    );
    expect(
      Overrides.none.isEmpty,
      isTrue,
      reason: "no overrides should change nothing",
    );
  });

  test("a cell without rounds covers every round, a knob only its name", () {
    final overrides = Overrides({
      StudioSetting.length.on("Launch/bounce/drop"): 1.seconds,
      StudioSetting.length.on("Launch/bounce#2/drop"): 2.seconds,
      StudioSetting.knob.on("turn#2"): 0.5,
    });

    expect(
      overrides.valueOf<Duration>(StudioSetting.length, "Launch/bounce#3/drop"),
      1.seconds,
      reason: "a cell without rounds should cover the third round",
    );
    expect(
      overrides.valueOf<Duration>(StudioSetting.length, "Launch/bounce#2/drop"),
      2.seconds,
      reason: "the cell of the round should win over the one without",
    );
    expect(
      overrides.valueOf<Duration>(StudioSetting.hold, "Launch/bounce#2/drop"),
      isNull,
      reason: "another setting of the same key should not be found",
    );
    expect(
      overrides.valueOf<Object>(StudioSetting.knob, "turn"),
      isNull,
      reason: "a knob name has no rounds to leave out",
    );
  });

  test("overrides refuse a value that is not of its setting's kind", () {
    expect(
      () => Overrides({StudioSetting.hold.on("Launch/intro"): 6000}),
      throwsArgumentError,
      reason: "a hold should be a Duration, not milliseconds",
    );
  });

  test("a knob holds lists and maps, which compare by what they hold", () {
    final cell = StudioSetting.knob.on("scores");
    List<Object?> rows() => [
      {"player": "Blue", "points": 3},
    ];
    final given = rows();
    final overrides = Overrides({cell: given});
    expect(
      Overrides.fromJson(overrides.toJson()),
      overrides,
      reason: "rows should travel through JSON unchanged",
    );
    given.clear();
    expect(
      overrides,
      Overrides({cell: rows()}),
      reason: "the overrides should not change with the list they were given",
    );
    expect(
      Overrides({cell: rows()}).hashCode,
      overrides.hashCode,
      reason: "the same rows should be the same overrides in a map",
    );
    expect(
      StudioValue.json.parse(StudioValue.json.show(rows())),
      rows(),
      reason: "rows should read back from the text a tool shows",
    );
  });

  test("every setting reads, shows and travels as JSON the same way", () {
    final samples = <StudioValue, (String, Object)>{
      StudioValue.duration: ("1.5s", 1500.ms),
      StudioValue.json: ("0.8", 0.8),
      StudioValue.factor: ("1.5x", 1.5),
    };
    for (final setting in StudioSetting.values) {
      final (text, value) = samples[setting.value]!;
      expect(
        setting.value.parse(text),
        value,
        reason: "${setting.name} should read $text",
      );
      expect(
        setting.value.parse(setting.value.show(value)),
        value,
        reason: "${setting.name} should read back what it shows",
      );
      final key = switch (setting.kind) {
        StudioKind.stage => "Launch/intro",
        StudioKind.beat => "Launch/intro/rise",
        StudioKind.mark => "Launch/intro/rise@top",
        StudioKind.knob => "turn",
      };
      final overrides = Overrides({setting.on(key): value});
      expect(
        Overrides.fromJson(overrides.toJson()),
        overrides,
        reason: "${setting.name} should travel through JSON unchanged",
      );
    }
    expect(
      Overrides.fromJson({
        "Launch/intro": {"hold": 6000, "volume": 0.5},
      }),
      Overrides({StudioSetting.hold.on("Launch/intro"): 6.seconds}),
      reason: "a setting this Presentor does not know should be left out",
    );
  });

  test("unreached cells describe themselves by setting", () {
    final unreached = UnreachedKeys([
      StudioSetting.hold.on("Launch/lifoff"),
      StudioSetting.knob.on("trun"),
    ]);
    expect(unreached.describe(), [
      "no stage has the key Launch/lifoff for its hold",
      "no slide shown reads the knob trun",
    ], reason: "each setting should get one line in its kind's words");
    expect(unreached.toJson(), {
      "hold": ["Launch/lifoff"],
      "knob": ["trun"],
    }, reason: "the JSON should name each setting as the file does");
  });

  test("durations read short", () {
    expect(
      1500.ms,
      const Duration(milliseconds: 1500),
      reason: "1500.ms should be one and a half seconds",
    );
    expect(
      1.5.seconds,
      const Duration(milliseconds: 1500),
      reason: "fractional seconds should keep their milliseconds",
    );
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
