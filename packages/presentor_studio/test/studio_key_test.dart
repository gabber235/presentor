import "package:presentor_studio/presentor_studio.dart";
import "package:test/test.dart";

void main() {
  test("keys of the grammar are accepted", () {
    for (final key in [
      "Intro",
      "Intro/title",
      "Launch/fall/bounce#2/drop",
      "Launch/fall/bounce/drop@hit",
      "Launch/fall/bounce#12/drop#3@hit",
      "Queue/flow/@queue/drop#4",
      "@queue/drop",
      "Intro/a title with spaces.and dots",
    ]) {
      expect(StudioKey.isKey(key), isTrue, reason: '"$key" is a key');
    }
  });

  test("anything else is rejected", () {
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
      expect(StudioKey.isKey(key), isFalse, reason: '"$key" is no key');
    }
  });

  test("marks, names and rounds", () {
    expect(
      StudioKey.isMark("Launch/climb@arrive"),
      isTrue,
      reason: "a key ending in @name after a beat is a mark",
    );
    expect(
      StudioKey.isMark("Queue/@queue/drop"),
      isFalse,
      reason: "an actor scope is not a mark",
    );
    expect(StudioKey.isName("title"), isTrue, reason: "a plain name");
    for (final name in ["", "a/b", "a#1", "a@b"]) {
      expect(StudioKey.isName(name), isFalse, reason: '"$name" is no name');
    }
    expect(
      StudioKey.withoutRounds("Launch/fall/bounce#2/drop#10@hit"),
      "Launch/fall/bounce/drop@hit",
      reason: "every round should be left out",
    );
  });

  test("check names the kind a key is for", () {
    expect(
      () => StudioKey.check("Launch/climb@arrive", StudioKind.mark),
      returnsNormally,
      reason: "a mark key sets a mark",
    );
    expect(
      () => StudioKey.check("Launch/climb", StudioKind.beat),
      returnsNormally,
      reason: "a beat key sets a beat",
    );
    expect(
      () => StudioKey.check("Launch/climb", StudioKind.mark),
      throwsA(isA<FormatException>()),
      reason: "a mark needs a mark key",
    );
    expect(
      () => StudioKey.check("Launch/climb@arrive", StudioKind.hold),
      throwsA(isA<FormatException>()),
      reason: "a mark key sets nothing but a mark",
    );
  });
}
