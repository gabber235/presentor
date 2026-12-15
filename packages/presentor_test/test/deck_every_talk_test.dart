import "dart:convert";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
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

  testWidgets("the kinds request lists the kinds every talk's play hits", (
    tester,
  ) async {
    final decks = {
      "one": Deck(
        title: "One",
        slides: [
          _Beats("A", [_Kit.tick.at("half"), const SoundKind("pop").atEnd]),
        ],
      ),
      "two": Deck(title: "Two", slides: const [_Beats("B", [])]),
    };
    final out = "${folder.path}/out";
    await runDeckRequest(
      tester,
      decks,
      DeckRequest.parse(["kinds"]).forRun(deck: null, out: out),
    );
    final report =
        jsonDecode(File("$out/report.json").readAsStringSync()) as Map;

    expect(
      report["talks"],
      {
        "one": [
          {"name": "pop", "importance": "normal"},
          {"name": "tick", "importance": "low"},
        ],
        "two": <Object?>[],
      },
      reason:
          "each talk should list the kinds its play hits, a kit's among "
          "them, by name with its importance",
    );
  });
}
