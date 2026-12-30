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
    "a tube that grows": const Shape.tube(
      [(0, 0, 10), (100, 40, 10), (200, 0, 60)],
      radii: [4, 12, 8],
      surface: ink,
    ),
    "a skin around rings": Shape.skin(
      [
        for (final (radius, z) in const [
          (40.0, 0.0),
          (60.0, 30.0),
          (20.0, 80.0),
        ])
          [
            for (final (x, y) in const [(1, 1), (-1, 1), (-1, -1), (1, -1)])
              (radius * x, radius * y, z),
          ],
      ],
      surface: ink,
      isAround: true,
      hasEnds: true,
    ),
    "a skin around rings the other way": Shape.skin(
      [
        for (final (radius, z) in const [
          (40.0, 0.0),
          (60.0, 30.0),
          (20.0, 80.0),
        ])
          [
            for (final (x, y) in const [(1, -1), (-1, -1), (-1, 1), (1, 1)])
              (radius * x, radius * y, z),
          ],
      ],
      surface: ink,
      isAround: true,
      hasEnds: true,
    ),
    "a turned knob": Shape.turned(const [
      (30, 0),
      (30, 10),
      (18, 14),
      (18, 40),
      (0, 42),
    ], surface: ink),
    "a rail": Shape.rail(
      const [(0, 0, 0), (80, 10, 20), (160, 60, 20)],
      width: 20,
      thickness: 6,
      corner: 2,
      facing: (0, 0, 1),
      surface: ink,
    ),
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
      closeTo(600 * 40 + 200 * 100, 1),
      reason: "The sides should be 40 high all around, and close it below",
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

  test("an open skin shows its front to who reads its rows", () {
    final sheet = Shape.skin(const [
      [(0, 0, 0), (100, 0, 0)],
      [(0, 50, 0), (100, 50, 0)],
    ], surface: ink);
    final normal = Vector3.array(sheet.pieces.single.normals);
    expect(
      normal.dot(engineWay(0, 0, 1)),
      closeTo(1, 1e-6),
      reason: "Rows that run right and down face the viewer",
    );
  });

  test("a print lies on a skin where its page was held", () {
    final skin = Shape.skin(
      const [
        [(0, 0, 0), (100, 0, 30)],
        [(0, 50, 0), (100, 50, 30)],
      ],
      surface: ink,
      print: const Print.from(Spot(50, 25), Size(200, 100)),
    );
    final piece = skin.pieces.single;
    expect(piece.top, isTrue, reason: "The page should show on it");
    expect(
      piece.onPage.reduce((a, b) => a < b ? a : b),
      closeTo(.25, 1e-6),
      reason: "A page twice as large should lie a quarter past each side",
    );
    expect(
      piece.onPage.reduce((a, b) => a > b ? a : b),
      closeTo(.75, 1e-6),
      reason: "And that holds at its other end",
    );
  });

  test("shapes of one surface in a group are drawn at once", () {
    const box = Shape.box(20, 20, 20, surface: ink);
    final group = Shape.group([
      for (var at = 0; at < 30; at++) box.at(Spot(at * 30, 0)),
      const Shape.box(
        20,
        20,
        20,
        surface: Surface(Color(0xffcc3311)),
      ).at(const Spot(0, 40)),
    ]);
    expect(
      group.pieces,
      hasLength(2 * box.pieces.length),
      reason: "A surface needs no more pieces for more boxes",
    );
    expect(
      group.pieces.map((it) => it.area).reduce((a, b) => a + b),
      closeTo(31 * box.pieces.map((it) => it.area).reduce((a, b) => a + b), .1),
      reason: "And no box should be missing from it",
    );
  });

  test("a lamp in a group shines from where it was put", () {
    final group = Shape.group([
      const Shape.lamp(strength: 2).at(const Spot(100, 50, z: 40)),
    ]).at(const Spot(10, 0));
    final lamp = group.lamps.single;
    expect(
      lamp.place.getTranslation().distanceTo(enginePoint(110, 50, 40)),
      lessThan(1e-6),
      reason: "It should move along with every shape it is in",
    );
    expect(lamp.strength, 2, reason: "Moving should not change its strength");
    expect(
      group.pieces,
      isEmpty,
      reason: "A lamp has no form of its own to draw",
    );
  });
}
