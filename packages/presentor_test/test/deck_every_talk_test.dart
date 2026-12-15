import "dart:convert";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

/// Kinds as a kit package shares them: declared away from the talk that
/// plays them, so only a play of the talk finds them.
abstract final class _Kit {
  static const tick = SoundKind("tick", importance: SoundImportance.low);
}

class _Beats extends Slide {
  const _Beats(this.id, this.sounds);

  @override
  final String id;

  final List<SoundHit> sounds;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat(
        "move",
        300.ms,
        (time) => _height(1.0, time),
        marks: const {"half": 0.5},
        sounds: sounds,
      );
    });
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("deck_kinds"));
  tearDown(() => folder.deleteSync(recursive: true));

  testWidgets("a timeline without a talk plays every talk, with its studio "
      "file and kinds", (tester) async {
    final decks = {
      "one": Deck(
        title: "One",
        slides: [
          _Beats("A", [_Kit.tick.at("half"), const SoundKind("pop").atEnd]),
        ],
      ),
      "two": Deck(title: "Two", slides: const [_Beats("B", [])]),
    };
    final studioFile = "${folder.path}/one.db";
    StudioStore.create(studioFile)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.length.on("A/intro/move"), 600.ms),
        ]),
      )
      ..close();
    final out = "${folder.path}/out";
    await runDeckRequest(
      tester,
      decks,
      DeckRequest.parse([
        "timeline",
      ]).forRun(deck: null, out: out, studioFiles: {"one": studioFile}),
    );
    final report =
        jsonDecode(File("$out/report.json").readAsStringSync()) as Map;
    final talks = (report["talks"] as Map).cast<String, Map>();

    expect(
      {
        for (final MapEntry(key: id, value: timeline) in talks.entries)
          id: timeline["kinds"],
      },
      {
        "one": {
          "A/intro/move@half": {"name": "tick", "importance": "low"},
          "A/intro/move@end": {"name": "pop", "importance": "normal"},
        },
        "two": <String, Object?>{},
      },
      reason:
          "each talk's timeline should carry the kinds its play hits, a "
          "kit's among them, by cue with its importance",
    );
    final beat =
        (((talks["one"]!["slides"] as List).single as Map)["stages"] as List)
                .single["beats"]
                .single
            as Map;
    expect(
      beat["lengthMs"],
      600,
      reason: "each talk should play with its own studio file",
    );
  });

  test("a timeline without a talk refuses the options of one talk", () {
    for (final option in [
      ["--slide", "1"],
      ["--hold", "2s"],
    ]) {
      expect(
        () => DeckRequest.parse(["timeline", ...option]),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            contains("talk"),
          ),
        ),
        reason:
            "timeline ${option.first} without a talk should be refused, "
            "saying it needs a talk, not dropped",
      );
      expect(
        DeckRequest.parse(["timeline", "one", ...option]).deck,
        "one",
        reason: "timeline ${option.first} of one talk should still be taken",
      );
    }
  });

  testWidgets("each talk's timeline is checked as the timeline of one talk "
      "is", (tester) async {
    final decks = {
      "one": Deck(
        title: "One",
        slides: const [_Beats("A", [])],
        overrides: Overrides({StudioSetting.length.on("A/intro/gone"): 600.ms}),
      ),
      "two": Deck(title: "Two", slides: const [_Beats("B", [])]),
    };
    final out = "${folder.path}/out";
    await runDeckRequest(
      tester,
      decks,
      DeckRequest.parse(["timeline"]).forRun(deck: null, out: out),
    );
    final talks =
        ((jsonDecode(File("$out/report.json").readAsStringSync())
                    as Map)["talks"]
                as Map)
            .cast<String, Map>();
    expect(
      [
        for (final id in ["one", "two"]) talks[id]!["unreachedOverrides"],
      ],
      [isNotNull, isNull],
      reason:
          "a talk's override that no beat reaches should be named in its "
          "timeline, as the timeline of that one talk names it",
    );
    expect(
      File("$out/report.txt").readAsStringSync(),
      contains("warning: "),
      reason: "the report should warn of the unreached override",
    );
  });
}
