import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/src/studio/studio_source.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";

import "fixtures/studio.g.dart";

/// The rows the fixture was generated from.
final _rows = StudioTimes(
  holds: {"Launch/intro": const Duration(seconds: 6)},
  beats: {"Launch/intro/rise": const Duration(milliseconds: 1400)},
);

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat("rise", 1.seconds, (time) => _height(1.0, time));
    });
    yield* ref.stage("orbit", (ref) sync* {
      yield* ref.waitFor(200.ms);
    });
  }
}

String _unformatted(String source) => source
    .replaceAll(RegExp(r"\s+"), "")
    .replaceAll(RegExp(r",(?=[)\]}])"), "");

void main() {
  test("the fixture is what presentor generate writes", () {
    expect(
      _unformatted(File("test/fixtures/studio.g.dart").readAsStringSync()),
      _unformatted(studioSource(_rows)),
      reason:
          "the fixture must be the generator's output, so that importing it "
          "proves the output compiles; write it again from the rows above",
    );
  });

  testWidgets("a talk plays its studio hold in a take", (tester) async {
    final deck = Deck(title: "Launch", slides: const [_Launch()]);
    final plain = await tester.take(deck, 0);
    final studio = await tester.take(
      deck.copyWith(overrides: deck.overrides.merge(studioOverrides)),
      0,
    );

    expect(
      plain.script.first.hold,
      isNull,
      reason: "without the studio the stage has no hold",
    );
    expect(
      studio.script.first.length,
      Animator.onFrame(6.seconds),
      reason: "the stage should stay up for the studio's hold, on its frame",
    );
    expect(
      studio.script.first.beats.single.length,
      1400.ms,
      reason: "the beat should last the studio's length",
    );
  });
}
