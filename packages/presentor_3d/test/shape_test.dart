import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/shape.dart" show Piece;
import "package:vector_math/vector_math.dart" hide Colors;

const ink = Surface(Color(0xff336699));

extension on Piece {
  List<Vector3> corners(int triangle) => [
    for (var at = 0; at < 3; at++)
      Vector3.array(positions, indices[triangle * 3 + at] * 3),
  ];

  /// Whether every triangle faces the way its corners' normals point.
  bool get facesOut {
    for (var triangle = 0; triangle < indices.length ~/ 3; triangle++) {
      final [a, b, c] = corners(triangle);
      final way = (b - a).cross(c - a);
      if (way.length < 1e-9) continue;
      final normal = Vector3.array(normals, indices[triangle * 3] * 3);
      if (way.dot(normal) <= 0) return false;
    }
    return true;
  }

  double get area => [
    for (var triangle = 0; triangle < indices.length ~/ 3; triangle++)
      if (corners(triangle) case [final a, final b, final c])
        (b - a).cross(c - a).length / 2,
  ].fold(0, (sum, area) => sum + area);
}

void main() {
  final shapes = <String, Shape>{
    "a box": const Shape.box(200, 100, 40, surface: ink),
    "a rounded box": const Shape.box(
      200,
      100,
      40,
      corner: 20,
      edge: 6,
      surface: ink,
    ),
    "a ring": Shape.outline(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: 60))
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: 30)),
      20,
      edge: 3,
      surface: ink,
    ),
    "a bent sheet": const Shape.sheet(300, 200, bend: 80, surface: ink),
    "a tube": const Shape.tube([
      (0, 0, 10),
      (100, 40, 10),
      (200, 0, 60),
    ], surface: ink),
    "a turned box": const Shape.box(
      200,
      100,
      40,
      surface: ink,
    ).at(const Spot(30, 20, z: 5, turn: 40, tilt: 30, roll: 10)),
  };
  for (final MapEntry(key: name, value: shape) in shapes.entries) {
    test("$name shows its outside", () {
      for (final piece in shape.pieces) {
        expect(
          piece.facesOut,
          isTrue,
          reason: "No triangle should be turned inside out",
        );
      }
    });
  }

  test("a box has exactly its own size", () {
    final [sides, top] = shapes["a box"]!.pieces;
    const square = unitsPerPixel * unitsPerPixel;
    expect(
      top.area / square,
      closeTo(200 * 100, 1),
      reason: "The top should be 200 by 100",
    );
    expect(
      sides.area / square,
      closeTo(600 * 40, 1),
      reason: "The sides should be 40 high all around",
    );
  });

  test("the page of a box covers its top from corner to corner", () {
    final top = shapes["a box"]!.pieces.last;
    for (var at = 0; at < top.positions.length ~/ 3; at++) {
      final x = top.positions[at * 3] / unitsPerPixel;
      final y = top.positions[at * 3 + 2] / unitsPerPixel;
      expect(
        top.onPage[at * 2],
        closeTo((x + 100) / 200, .001),
        reason: "Left to right on the page",
      );
      expect(
        top.onPage[at * 2 + 1],
        closeTo((y + 50) / 100, .001),
        reason: "Top to bottom on the page",
      );
    }
  });

  test("a ring leaves its hole open", () {
    final top = shapes["a ring"]!.pieces.last;
    const square = unitsPerPixel * unitsPerPixel;
    expect(
      top.area / square,
      closeTo(3.1416 * (57 * 57 - 33 * 33), 60),
      reason: "Only the ring inside its rounded edges should be filled",
    );
  });

  test("shapes that say the same are one shape", () {
    expect(
      const Shape.box(1, 2, 3, surface: ink),
      Shape.box(1.0, 2, 3, surface: Surface(ink.color)),
      reason: "Equal values should share one mesh",
    );
    expect(
      const Shape.sheet(1, 2, bend: 3, surface: ink),
      isNot(const Shape.sheet(1, 2, bend: 4, surface: ink)),
      reason: "Another bend is another shape",
    );
  });

  test("the rough form of a box closes around its middle", () {
    final [form] = shapes["a box"]!.rough;
    final middle = shapes["a box"]!.around.$1;
    Vector3 corner(int at) => Vector3.array(form.corners, at * 3);
    for (var at = 0; at < form.corners.length ~/ 3; at += 3) {
      final way = (corner(at + 1) - corner(at)).cross(
        corner(at + 2) - corner(at),
      );
      expect(
        way.dot(corner(at) - middle),
        greaterThan(0),
        reason: "Triangle ${at ~/ 3} should face out",
      );
    }
  });
}
