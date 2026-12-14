import "dart:io";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart";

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

void main() {
  test("a missing studio file plays as the code says", () {
    expect(
      StudioStore.read(
        "${Directory.systemTemp.path}/none/studio.db",
        (store) => store.overrides,
      ),
      Overrides.none,
      reason: "a talk without a studio file has no studio settings",
    );
  });

  testWidgets("a talk plays the studio hold it reads from studio.db", (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync("studio_overrides");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";
    StudioStore.create(path)
      ..write({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.length.on("Launch/intro/rise"): 1400.ms,
      })
      ..close();
    final deck = Deck(title: "Launch", slides: const [_Launch()]);
    final plain = await tester.take(deck, 0);
    final studio = await tester.take(
      deck.withStudio(StudioStore.read(path, (store) => store.overrides)),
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
