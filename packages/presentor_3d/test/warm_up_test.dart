import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

import "support.dart";

const _blue = Surface(Color(0xff2f6fb0));

class _Empty extends Slide {
  const _Empty();

  @override
  String get id => "empty";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("empty", (ref) sync* {});
  }
}

/// A show during which the graphics card fails while it gets ready, for as
/// long as it [isBroken].
class _Show extends Presentor {
  _Show({required this.isBroken})
    : super(signals: Signals(), slides: const [_Empty()]);

  bool isBroken;

  @override
  ValueListenable<bool> get awake =>
      isBroken ? throw StateError("The card is lost.") : super.awake;
}

// What the card has built stays for every later test in a file, so the first
// one here has to be the one that gets it ready.
void main() {
  testWidgets("a card that fails to get ready says so, and may try again", (
    tester,
  ) async {
    final room = Space("room");
    final box = Solid(
      "box",
      const Spot(320, 120, z: 20),
      (read) => const Shape.box(200, 100, 40, surface: _blue),
      space: room,
    );
    final show = _Show(isBroken: true);
    addTearDown(show.dispose);
    final stage = Stage(tester, [room, box], use: DrawnFor.audience);
    await stage.start();
    stage.space.presentor = show;
    await stage.settle();
    expect(
      tester.takeException(),
      isStateError,
      reason: "The console says what went wrong",
    );
    expect(stage.space.error, isStateError, reason: "Nobody should wait on");
    expect(stage.space.isWarm, isFalse, reason: "The card is not ready");

    show.isBroken = false;
    await tester.tapAt(const Offset(320, 280));
    await stage.settle();
    expect(stage.space.error, isNull, reason: "The card is back");
    expect(
      stage.at(320, 120),
      looksLike(_blue.color, within: 6),
      reason: "The box shows after all",
    );
  });

  testWidgets("a space that goes away while the card gets ready says nothing", (
    tester,
  ) async {
    final room = Space("room", light: const Light());
    final box = Solid(
      "box",
      const Spot(320, 120, z: 20),
      (read) => const Shape.box(200, 100, 40, surface: _blue),
      space: room,
    );
    final show = _Show(isBroken: false);
    addTearDown(show.dispose);
    final stage = Stage(tester, [room, box], use: DrawnFor.audience);
    await stage.start();
    final space = stage.space..presentor = show;
    await tester.runAsync(() async {
      while (space.scene == null) {
        await Future<void>.delayed(1.ms);
      }
      await tester.pump(16.ms);
    });
    expect(space.isWarm, isFalse, reason: "It has to be on its way still");
    await tester.runAsync(() async {
      await tester.pumpWidget(const SizedBox());
      await Future<void>.delayed(500.ms);
    });
    await tester.pump();
    expect(tester.takeException(), isNull, reason: "Nobody misses it");
    expect(space.holdsNothing, isTrue, reason: "It left with its slide");
  });
}
