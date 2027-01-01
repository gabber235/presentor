import "dart:ui" show Offset, Size;

import "package:flutter/animation.dart" show Curves;
import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/shot.dart" show LegEdit, Sight;
import "package:presentor_3d/src/viewpoint.dart" show viewpointOf;
import "package:vector_math/vector_math.dart";

const page = Size(1920, 1080);

extension on Shot {
  Sight get sight => resolve(page, (_) => null);

  Vector3 get eye => sight.eye;
}

Shot shot(double x, double y, {double turn = 0}) =>
    Shot.at(x, y, height: 400, turn: turn, tilt: 60, lens: 40);

void main() {
  final path = ShotPath(shot(0, 0), [
    ShotLeg(2, 4, shot(1000, 0, turn: 30)),
    ShotLeg(5, 4, shot(1000, 600, turn: -20)),
  ]);

  test("the ways of a path stay as they were given", () {
    const home = Shot.page();
    final given = [
      const ShotLeg(1, 1, home, id: "near"),
      const ShotLeg(4, 1, home, id: "far"),
    ];
    final path = ShotPath(home, given);
    given.removeLast();
    final edited = path.edited(
      const PathEdits().having("near", const LegEdit(start: 1)),
    );
    for (final (name, one) in [("given", path), ("edited", edited)]) {
      expect(
        () => one.legs.add(one.legs.first),
        throwsUnsupportedError,
        reason: "The $name path would get two shots with one id",
      );
      expect(one.ids, ["start", "near", "far"], reason: "It has its shots");
    }
  });

  test("a camera on a path starts and ends at its views", () {
    expect(
      path.at(0).eye.distanceTo(shot(0, 0).eye),
      lessThan(1e-3),
      reason: "Before its first leg it should stand at the start",
    );
    expect(
      path.at(20).eye.distanceTo(shot(1000, 600, turn: -20).eye),
      lessThan(1e-3),
      reason: "After its last leg it should stand at the end",
    );
  });

  test("a leg that starts before the last one ends blends into it", () {
    const step = 1 / 60;
    var before = Vector3.zero();
    for (var time = 1.0; time < 10; time += step) {
      final speed = path.at(time + step).eye - path.at(time).eye;
      expect(
        speed.distanceTo(before),
        lessThan(.02),
        reason: "The camera should never jolt, and it does at $time s",
      );
      before = speed;
    }
    expect(
      (path.at(5.5 + step).eye - path.at(5.5).eye).length,
      greaterThan(.01),
      reason: "It should not stop between two legs",
    );
  });

  test("a camera leans into its turns and stands level at rest", () {
    expect(
      path.at(4).sight.roll,
      isNot(closeTo(0, .05)),
      reason: "While it turns it should lean",
    );
    expect(
      path.at(20).sight.roll,
      closeTo(0, 1e-6),
      reason: "At rest it should stand level",
    );
  });

  test("a held camera sways, and one on a stand does not", () {
    expect(
      path.at(20).eye.distanceTo(path.at(23).eye),
      0,
      reason: "On a stand nothing should move after the last leg",
    );
    expect(
      path.at(20, held: 20).eye.distanceTo(path.at(23, held: 23).eye),
      inExclusiveRange(0, .3),
      reason: "In a hand it should drift, but never far",
    );
  });

  test("the way of a leg can have a curve of its own", () {
    final even = ShotPath(shot(0, 0), [
      ShotLeg(0, 4, shot(1000, 0), curve: Curves.linear),
    ], leans: 0);
    expect(
      even.at(1).eye.distanceTo(shot(250, 0).eye),
      lessThan(1e-3),
      reason: "A quarter of an even way should be a quarter of the distance",
    );
  });

  test("a shifted shot looks the same way from further on", () {
    final shifted = shot(0, 0).shifted(10, 20, 30);
    expect(
      (shifted.eye - shot(0, 0).eye).distanceTo(Vector3(.1, .3, .2)),
      lessThan(1e-6),
      reason: "The camera should move by exactly what was said",
    );
    expect(
      shifted.sight.turn,
      shot(0, 0).sight.turn,
      reason: "It should not turn",
    );
  });

  test("a viewpoint draws the middle of the page in its middle", () {
    final view = viewpointOf(const Shot.page().sight, page);
    for (final point in const [Offset(960, 540), Offset(1060, 300)]) {
      expect(
        (view.project(point.dx, point.dy, 0)! - point).distance,
        lessThan(.01),
        reason: "The page from straight above should look like the slide",
      );
    }
    expect(
      view.project(960, 540, 1e6),
      isNull,
      reason: "What is behind the camera is nowhere in the picture",
    );
  });

  test("a shot told by something that moves shows the same picture", () {
    const size = Size(1920, 1080);
    const place = Spot(300, 200, z: 90, turn: 40, tilt: 12, roll: -25);
    const shot = Shot.at(500, 420, height: 700, z: 30, turn: 25, tilt: 50);
    final seen = shot.resolve(size, (_) => null);
    final told = shot.relativeTo(place).resolve(size, (_) => null);
    for (final point in [
      Vector3(0, 0, 0),
      Vector3(.8, .3, -.4),
      Vector3(-.5, 1, .9),
    ]) {
      final there = seen.project(place.toParent.transformed3(point), size)!.$1;
      final here = told.project(point, size)!.$1;
      expect(
        (there - here).distance,
        lessThan(.05),
        reason: "$point of the thing should stay where it is in the picture",
      );
    }
  });
}
