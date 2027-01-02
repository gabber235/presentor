import "dart:ui" as ui;

import "package:a_light_on_the_water/a_light_on_the_water.dart";
import "package:a_light_on_the_water/src/day.dart";
import "package:a_light_on_the_water/src/knee.dart";
import "package:a_light_on_the_water/src/loose.dart";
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

  test("the needle stays where it was while the day passes", () {
    for (final now in [97.0, 101.0, 105.0, 108.5]) {
      expect(
        Moment(now, now, now - 55.2).needleTurn.abs(),
        lessThan(2),
        reason: "Nobody should see at $now seconds that anything is wrong",
      );
    }
  });

  test("the sun goes over the plane without a step", () {
    final all = [
      for (var late = 0.0; late <= 1; late += .05) Daylight.code.after(late),
    ];
    for (var i = 1; i < all.length; i++) {
      expect(
        all[i].sun.dot(all[i - 1].sun),
        greaterThan(.99),
        reason: "The shadows should move over the cabin and never jump",
      );
    }
    expect(
      all.last.sun.z,
      lessThan(all.first.sun.z),
      reason: "Late in the day the sun should stand lower",
    );
  });

  test("Norfolk is somewhere else after the other stations", () {
    expect(
      const Moment(117.4, 117.4, 62.2).needleTurn,
      closeTo(52, 2),
      reason: "The needle should rest on a completely different direction",
    );
  });

  test("the needle goes along with its shaft at first and then lets go", () {
    const early = Moment(122.4, 122.4, 67.2);
    expect(
      early.dragged,
      closeTo(early.shaft, 2),
      reason: "As long as it holds, the needle should turn with the shaft",
    );
    const late = Moment(128, 128, 72.8);
    expect(
      (late.shaft - late.dragged).abs(),
      greaterThan(90),
      reason: "Anyone should see that the needle no longer sits on its shaft",
    );
  });

  test("the eye is still on its way when the last word is said", () {
    const after = Moment(128, 128, 72.8);
    expect(
      after(staysClose),
      inExclusiveRange(.5, .97),
      reason: "The close up should neither stand still nor break off",
    );
    expect(
      staysClose.start,
      lessThan(closesIn.start + closesIn.length * .4),
      reason:
          "The slow way should begin while the eye still comes closer, or the "
          "picture slows down and then speeds up again",
    );
  });
}
