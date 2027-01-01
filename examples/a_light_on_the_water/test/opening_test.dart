import "dart:ui" as ui;

import "package:a_light_on_the_water/a_light_on_the_water.dart";
import "package:a_light_on_the_water/src/knee.dart";
import "package:a_light_on_the_water/src/paper.dart";
import "package:a_light_on_the_water/src/score.dart";
import "package:a_light_on_the_water/src/space.dart";
import "package:a_light_on_the_water/src/stage.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

class _Asked extends Fake implements FirstPicture {
  final looks = <String>[];

  @override
  ui.Image? find(String look) {
    looks.add(look);
    return null;
  }
}

void main() {
  final [still, spotted, ...] = chapters["A point of light"]!;

  test("the talk opens on a picture that waits for the first click", () {
    final signals = Signals();
    expect(still.isStill, isTrue, reason: "Nothing should move at first");
    expect(
      story.now(signals.read),
      3,
      reason: "The still should show the moment at which the story starts",
    );
    expect(
      signals.read(breathing),
      0,
      reason: "The sea should stand still until the first click",
    );
  });

  testWidgets("the talk can open with a picture of its first moment", (
    tester,
  ) async {
    final asked = _Asked();
    tester.binding.deferFirstFrame();
    addTearDown(tester.binding.allowFirstFrame);
    await tester.pumpWidget(
      MaterialApp(
        home: FirstPictureScope(
          asked,
          child: Builder(
            builder: (context) => aLightOnTheWaterDeck.build(
              context,
              start: PresentationPosition.start,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      asked.looks,
      isNotEmpty,
      reason: "All that is painted in the cockpit looks the same everywhere",
    );
    await tester.pumpWidget(const SizedBox());
  });

  test("the story goes evenly through its first stretch", () {
    final signals = Signals();
    final story = Story([spotted]);
    for (final share in [0.0, .25, .5, .75, 1.0]) {
      signals.set(spotted.travelled, share);
      expect(
        story.now(signals.read),
        closeTo(3 + 17.6 * share, 1e-9),
        reason: "At $share of the stretch the story should be as far",
      );
    }
  });

  test("one stretch begins where the one before it ends", () {
    final all = [for (final chapter in chapters.values) ...chapter];
    for (var i = 1; i + 1 < all.length; i++) {
      expect(
        all[i + 1].start,
        closeTo(all[i].start + all[i].seconds, 1e-9),
        reason:
            "Nothing of the one take should be skipped or shown twice "
            "after ${all[i].name}",
      );
    }
  });

  test("the paper on the knee lies where that piece of the sea was", () {
    for (final (ahead, aside) in const [
      (0.0, 0.0),
      (40.0, -20.0),
      (-50.0, 35.0),
    ]) {
      final sea = Paper.onSea.at(V3(aside / paperScale, ahead / paperScale, 0));
      final paper = Paper.planeOnSea.at(const Paper(0).fromSea(sea));
      expect(
        (paper - sea).length,
        lessThan(1e-6),
        reason: "Nobody should see the sea become paper",
      );
    }
  });

  test("the needle looks for the beacon and finds it", () {
    expect(
      const Moment(89, 89, 0).needleTurn.abs(),
      greaterThan(45),
      reason: "Before there is a signal it should point nowhere",
    );
    expect(
      const Moment(96.9, 96.9, 0).needleTurn.abs(),
      lessThan(2),
      reason: "At the end it should point straight ahead",
    );
  });
}
