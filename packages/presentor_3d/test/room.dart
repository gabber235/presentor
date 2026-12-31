import "dart:math";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

const chalk = Surface(Color(0xffd8d4cc), rough: 1);
const brick = Color(0xffc02010);
const clear = Color(0x00ffffff);

/// How long a test with a room may take. Without a card its light and mirrors
/// take minutes, and longer when tests run side by side.
const roomTime = Timeout(Duration(minutes: 30));

/// A ball that mirrors all around it.
final ball = Shape.turned([
  for (var turn = -90; turn <= 90; turn += 6)
    (45 * cos(turn * pi / 180), 45 * sin(turn * pi / 180)),
], surface: const Surface(Color(0xffffffff), rough: .1, metal: 1));

/// A room with a floor, a back wall and a roof, seen from its open side.
List<Actor> room(
  String name,
  Light light, {
  List<Shape> things = const [],
  Shot? camera,
}) {
  final space = Space(
    name,
    light: light,
    camera:
        camera ?? Shot.from(const (320, 700, 100), to: const (320, 180, 90)),
    within: const ((120, 40, 0), (520, 340, 200)),
  );
  return [
    space,
    for (final (index, (spot, shape)) in [
      (const Spot(320, 180), const Shape.box(440, 320, 6, surface: chalk)),
      (const Spot(320, 30), const Shape.box(440, 20, 220, surface: chalk)),
      (
        const Spot(320, 180, z: 200),
        const Shape.box(440, 320, 20, surface: chalk),
      ),
      (const Spot(110, 180), const Shape.box(20, 320, 220, surface: chalk)),
      (const Spot(530, 180), const Shape.box(20, 320, 220, surface: chalk)),
      for (final thing in things) (const Spot(320, 180, z: 90), thing),
    ].indexed)
      Solid("$name $index", spot, (read) => shape, space: space),
  ];
}

extension Lightness on Color {
  /// How light it looks, from 0 for black to 1 for white.
  double get light => computeLuminance();
}
