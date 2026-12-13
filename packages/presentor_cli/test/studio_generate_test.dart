import "package:presentor_cli/src/generate_command.dart";
import "package:presentor_cli/src/studio/studio_source.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:test/test.dart";

void main() {
  test("generate writes the talk's studio overrides as Dart", () {
    final source = studioSource(
      StudioTimes(
        holds: {r"Intro/$title": const Duration(seconds: 6)},
        beats: {"Intro/title/rise": const Duration(milliseconds: 1400)},
        marks: {'Intro/title/"rise"@top': const Duration(milliseconds: 450)},
      ),
    );
    for (final part in [
      'import "package:presentor/presentor.dart";',
      "final studioOverrides = Overrides(",
      r'holds: {"Intro/\$title": 6000.ms}',
      'beats: {"Intro/title/rise": 1400.ms}',
      r'marks: {"Intro/title/\"rise\"@top": 450.ms}',
    ]) {
      expect(source, contains(part), reason: "the source should hold $part");
    }
    expect(
      studioSource(StudioTimes.none),
      contains("final studioOverrides = Overrides.none;"),
      reason: "a talk without rows plays as its code says",
    );
  });

  test("the launcher's talk list passes the studio overrides to the deck", () {
    final talks = [
      Talk(WorkspacePackage("intro", "/talks/intro"), "deck"),
      Talk(WorkspacePackage("outro", "/talks/outro"), "deck"),
    ];
    final source = talksSource(talks, studios: {"intro"});
    expect(
      source,
      contains('import "package:intro/studio.g.dart" as studio_intro;'),
      reason: "a talk with a studio file should import its timings",
    );
    expect(
      source,
      contains(
        '"intro": talk_intro.deck.copyWith(\n'
        "    overrides: talk_intro.deck.overrides.merge(studio_intro.studioOverrides),\n"
        "  ),",
      ),
      reason: "its deck should play the studio timings over its own",
    );
    expect(
      source,
      contains('"outro": talk_outro.deck,'),
      reason: "a talk without a studio file should not change",
    );
    expect(
      source,
      isNot(contains("package:outro/studio.g.dart")),
      reason: "a talk without a studio file gets no import",
    );
  });
}
