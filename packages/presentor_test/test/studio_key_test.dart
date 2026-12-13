import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The studio checks keys with its own grammar, since it runs without
/// Flutter; these hold it to the keys the framework's ScriptKey builds.
void main() {
  const names = ["Launch", "fall", "bounce", "a b.c", "x_1", "Ünï", "-"];
  const bad = ["", "a/b", "a#1", "a@b", "/", "#", "@"];

  test("both accept and reject the same names", () {
    for (final name in [...names, ...bad]) {
      final framework = _accepts(() => ScriptKey.check(name, "name"));
      expect(
        StudioKey.isName(name),
        framework,
        reason: 'the studio and ScriptKey should agree on the name "$name"',
      );
    }
    expect(StudioKey.separators.split("").toSet(), {
      "/",
      "#",
      "@",
    }, reason: "the studio should know the separators ScriptKey joins with");
  });

  test("every key ScriptKey builds is a studio key of its kind", () {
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
            expect(
              StudioKey.isKey(key),
              isTrue,
              reason: '"$key" built by ScriptKey should be a studio key',
            );
            expect(
              StudioKey.isMark(key),
              isMark,
              reason: '"$key" should ${isMark ? "" : "not "}be a mark',
            );
            expect(
              StudioKey.withoutRounds(key),
              ScriptKey.withoutRounds(key),
              reason: "both should leave out the rounds of $key alike",
            );
          }
        }
      }
    }
  });
}

bool _accepts(void Function() check) {
  try {
    check();
    return true;
  } on ArgumentError {
    return false;
  }
}
