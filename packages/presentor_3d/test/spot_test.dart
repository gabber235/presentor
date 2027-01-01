import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/presentor_3d.dart";

void main() {
  test("a point of a solid is found where the solid puts it", () {
    for (final (spot, point, there) in const [
      (Spot(10, 20, z: 5), (1.0, 2.0, 3.0), (11.0, 22.0, 8.0)),
      (Spot(10, 20, z: 5, turn: 90, scale: 2), (1.0, 0.0, 3.0), (10, 22, 11)),
      (Spot(10, 20, z: 5, tilt: 90), (4.0, 0.0, 3.0), (14.0, 23.0, 5.0)),
    ]) {
      final (x, y, z) = spot.carry(point.$1, point.$2, point.$3);
      for (final (name, now, wanted) in [
        ("x", x, there.$1),
        ("y", y, there.$2),
        ("z", z, there.$3),
      ]) {
        expect(
          now,
          closeTo(wanted, 1e-4),
          reason: "$name of $point on a solid at $spot, in pixels of the slide",
        );
      }
    }
  });
}
