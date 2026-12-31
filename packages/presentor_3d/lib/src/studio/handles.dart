import "dart:math";

import "package:material_ui/material_ui.dart" hide Matrix4;
import "package:presentor/presentor.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/light.dart";
import "package:presentor_3d/src/shot.dart";
import "package:presentor_3d/src/solid.dart";
import "package:presentor_3d/src/spot.dart";
import "package:presentor_3d/src/studio/space_handle.dart";
import "package:vector_math/vector_math.dart"
    show Matrix4, Vector3, radians2Degrees;

/// Degrees the camera or the sun goes in steps of, so what is saved stays
/// short.
const _fine = 10;

extension on double {
  double get inTenths => (this * _fine).roundToDouble() / _fine;

  /// This angle, whole rounds from it, as near to [other] as it gets.
  double near(double other) => this + ((other - this) / 360).round() * 360;
}

/// Names for the parts of one value that are dragged each by their own grip.
extension CalledEdit<T extends Object> on KnobEdit<T> {
  /// The same edit, called after the part of it that is dragged.
  KnobEdit<T> called(String label) =>
      part((value) => value, (_, value) => value, label: label);
}

/// Drags a solid over what it stands on by a ring in its middle, and once it
/// is chosen also up and around, with its outline where it is to stand.
class SpotHandle extends StatelessWidget {
  /// Creates the handle of the place of [solid] that [edit] changes.
  const SpotHandle(
    this.solid,
    this.edit,
    this.look, {
    required this.isChosen,
    super.key,
  });

  /// The solid.
  final Solid solid;

  /// The place to change.
  final KnobEdit<Spot> edit;

  /// How the space lies on the slide.
  final SpaceLook look;

  /// Whether to show all there is to drag.
  final bool isChosen;

  @override
  Widget build(BuildContext context) {
    final stance = look.view.stanceOf(solid);
    final whole = solid.whole;
    final under = whole == null
        ? Matrix4.identity()
        : look.view.stanceOf(whole)?.toSpace;
    if (stance == null || under == null) return const SizedBox.expand();
    final pixel = KnobHandle.of(context).pixel;
    final (middle, reach) = look.view.boundsOf(stance);
    final place = _Place(look, under, middle);
    final radius = max(
      reach * 1.15 * under.getMaxScaleOnAxis() * edit.value.scale,
      look.reach(52 * pixel),
    );
    final lift = look.reach(66 * pixel);
    final at = place.seen(edit.value);
    if (at == null) return const SizedBox.expand();
    final seenHigh = look.at(place.of(edit.value) + place.up.scaled(lift));
    // Seen from above, up points at the viewer: there is no line to follow.
    final onScreen = seenHigh == null || (seenHigh - at).distance < 24 * pixel;
    final above = Offset(0, -66 * pixel);
    final high = onScreen ? at + above : seenHigh;
    return KnobGrips(
      children: [
        if (isChosen)
          HandleLines([
            place.outline(
              stance.shape.footprint.map((it) => it.$1),
              edit.value,
              stance.shape.rise,
            ),
            place.ring(edit.value, radius),
            Path()..addPolygon([at, high], false),
          ]),
        KnobGrip(
          key: const ValueKey("place"),
          edit,
          anchor: Alignment.center,
          at: (spot) => place.seen(spot) ?? at,
          move: (spot, to) => place.moved(spot, to) ?? edit.value,
        ),
        if (isChosen)
          KnobGrip(
            key: const ValueKey("height"),
            edit.called("Height"),
            icon: Icons.height_rounded,
            cursor: SystemMouseCursors.resizeUpDown,
            at: (spot) => onScreen
                ? (place.seen(spot) ?? at) + above
                : look.at(place.of(spot) + place.up.scaled(lift)) ?? high,
            move: (spot, to) => onScreen
                ? spot.copyWith(
                    z: (spot.z + look.reach((high - to).dy) / unitsPerPixel)
                        .roundToDouble(),
                  )
                : place.lifted(spot, to, lift) ?? edit.value,
          ),
        if (isChosen)
          KnobGrip(
            key: const ValueKey("turn"),
            edit.called("Turn"),
            icon: Icons.rotate_left_rounded,
            cursor: SystemMouseCursors.grab,
            at: (spot) => look.at(place.onRing(spot, radius)) ?? at,
            move: (spot, to) => place.turned(spot, to) ?? edit.value,
          ),
      ],
    );
  }
}

/// Goes from the places of a solid to the slide and back.
class _Place {
  _Place(this.look, this.under, this.middle)
    : _up = under.rotated3(Vector3(0, 1, 0)),
      _back = Matrix4.inverted(under);

  final SpaceLook look;

  /// From what the solid stands in to the space.
  final Matrix4 under;

  /// The middle of the solid, in its own axes.
  final Vector3 middle;

  final Vector3 _up;
  final Matrix4 _back;

  /// How far over the slide a solid can go in one drag, in pixels, so one
  /// near the horizon does not end up far behind it.
  static const _far = 6000.0;

  Vector3 get up => _up.normalized();

  Vector3 of(Spot spot) =>
      under.transformed3(spot.toParent.transformed3(middle));

  Offset? seen(Spot spot) => look.at(of(spot));

  /// From one point to another of the space, in pixels of what the solid
  /// stands in.
  Vector3 _pixels(Vector3 way) => _back.rotated3(way).scaled(1 / unitsPerPixel);

  Spot? moved(Spot from, Offset to) {
    final start = of(from);
    final found = look.meet(to, through: start, facing: up);
    if (found == null) return null;
    final way = _pixels(found - start);
    if (way.length > _far) return null;
    return from.copyWith(
      x: (from.x + way.x).roundToDouble(),
      y: (from.y + way.z).roundToDouble(),
    );
  }

  Spot? lifted(Spot from, Offset to, double lift) {
    final start = of(from) + up.scaled(lift);
    final aside = (look.sight.eye - start).cross(up);
    if (aside.length2 == 0) return null;
    final found = look.meet(to, through: start, facing: up.cross(aside));
    if (found == null) return null;
    final way = _pixels(up.scaled((found - start).dot(up)));
    return way.length > _far
        ? null
        : from.copyWith(z: (from.z + way.y).roundToDouble());
  }

  Vector3 _around(Spot spot, double turn, double radius) =>
      of(spot) +
      under.rotated3(engineWayAt(turn, 90)).normalized().scaled(radius);

  Vector3 onRing(Spot spot, double radius) => _around(spot, -spot.turn, radius);

  Spot? turned(Spot from, Offset to) {
    final centre = of(from);
    final found = look.meet(to, through: centre, facing: up);
    if (found == null) return null;
    final way = _pixels(found - centre);
    final turn = -atan2(way.x, way.z) * radians2Degrees;
    return from.copyWith(turn: turn.near(from.turn).roundToDouble());
  }

  Path ring(Spot spot, double radius) => lineThrough([
    for (var turn = 0; turn <= 360; turn += 6)
      look.at(_around(spot, turn.toDouble(), radius)),
  ]);

  /// The box around a shape with [footprint] that rises [rise], where [spot]
  /// has it stand.
  Path outline(Iterable<Path> footprint, Spot spot, double rise) {
    final parts = [for (final path in footprint) path.getBounds()];
    if (parts.isEmpty) return Path();
    final box = parts.reduce((a, b) => a.expandToInclude(b));
    List<Offset?> sideAt(double z) => [
      for (final corner in [
        box.topLeft,
        box.topRight,
        box.bottomRight,
        box.bottomLeft,
        box.topLeft,
      ])
        look.at(
          under.transformed3(
            spot.toParent.transformed3(enginePoint(corner.dx, corner.dy, z)),
          ),
        ),
    ];
    final low = sideAt(0);
    final high = sideAt(rise);
    final path = lineThrough(low);
    if (rise < 1 || spot.depth < .01) return path;
    path.addPath(lineThrough(high), Offset.zero);
    for (var corner = 0; corner < 4; corner++) {
      path.addPath(lineThrough([low[corner], high[corner]]), Offset.zero);
    }
    return path;
  }
}

/// The line through [points], open where one is not to be seen.
Path lineThrough(Iterable<Offset?> points) {
  final path = Path();
  Offset? before;
  for (final point in points) {
    if (point != null) {
      before == null
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    before = point;
  }
  return path;
}

/// Turns the camera, brings it closer and aims it.
class ShotHandle extends StatelessWidget {
  /// Creates the handle of the shot that [edit] changes.
  const ShotHandle(this.edit, this.look, {super.key});

  /// The shot to change.
  final KnobEdit<Shot> edit;

  /// How the space lies on the slide.
  final SpaceLook look;

  /// Degrees the camera turns for a pixel of the screen.
  static const _perPixel = .3;

  @override
  Widget build(BuildContext context) {
    final pixel = KnobHandle.of(context).pixel;
    final shot = edit.value;
    final canTurn = shot.orbited(0, 0) != null;
    final canCome = shot.closer(2) != shot;
    final foot = look.box.bottomCenter - Offset(0, 30 * pixel);
    final above = foot - Offset(0, canTurn ? 44 * pixel : 0);
    return KnobGrips(
      children: [
        if (shot.middle case (final x, final y, final z))
          if (look.at(enginePoint(x, y, z)) case final at?)
            KnobGrip(
              key: const ValueKey("aim"),
              edit.called("Look at"),
              icon: Icons.filter_center_focus_rounded,
              at: (shot) => switch (shot.middle) {
                (final x, final y, final z) =>
                  look.at(enginePoint(x, y, z)) ?? at,
                null => at,
              },
              move: _aimed,
            ),
        if (canTurn)
          KnobGrip(
            key: const ValueKey("orbit"),
            edit,
            icon: Icons.threesixty_rounded,
            cursor: SystemMouseCursors.grab,
            step: pixel / _perPixel,
            at: (_) => foot,
            move: (shot, to) {
              final way = (to - foot) * (_perPixel / pixel);
              return shot.orbited(-way.dx, -way.dy)!.short;
            },
          ),
        if (canCome)
          KnobGrip(
            key: const ValueKey("closer"),
            edit.called("Closer"),
            icon: Icons.zoom_in_rounded,
            cursor: SystemMouseCursors.resizeUpDown,
            step: 4 * pixel,
            at: (_) => above,
            move: (shot, to) {
              final way = (to - above).dy / pixel;
              return shot.closer(exp(-way / 200)).short;
            },
          ),
      ],
    );
  }

  Shot _aimed(Shot from, Offset to) {
    final (x, y, z) = from.middle!;
    final found = look.meet(
      to,
      through: enginePoint(x, y, z),
      facing: engineWay(0, 0, 1),
    );
    if (found == null) return edit.value;
    final way = found - enginePoint(x, y, z);
    if (way.length > _Place._far * unitsPerPixel) return edit.value;
    return from
        .around(x + way.x / unitsPerPixel, y + way.z / unitsPerPixel)
        .short;
  }
}

extension on Shot {
  /// This shot with numbers no longer than they need to be.
  Shot get short => having(
    numbers.map(
      (name, number) => MapEntry(
        name,
        name == "fill" ? (number * 1000).round() / 1000 : number.inTenths,
      ),
    ),
  );
}

/// Drags the sun around the middle of the picture: from the side it is
/// dragged to the light comes, and the further out the lower it stands.
class LightHandle extends StatelessWidget {
  /// Creates the handle of the light that [edit] changes.
  const LightHandle(
    this.edit,
    this.look, {
    required this.isChosen,
    this.turned = 0,
    super.key,
  });

  /// The light to change.
  final KnobEdit<Light> edit;

  /// How the space lies on the slide.
  final SpaceLook look;

  /// Whether to show how far the sun can go.
  final bool isChosen;

  /// How many degrees further around the space has the light, such as one that
  /// goes along with a thing that turns.
  final double turned;

  @override
  Widget build(BuildContext context) {
    if (edit.value.isFlat) return const SizedBox.expand();
    final middle = look.box.center;
    final level = look.box.shortestSide * .42;
    Offset at(Light light) =>
        middle +
        Offset.fromDirection(
          (90 - light.turn - turned + look.sight.turn) / radians2Degrees,
          level * light.tilt / 90,
        );
    Light move(Light light, Offset to) {
      final way = to - middle;
      final tilt = min(way.distance / level * 90, 88.0);
      if (way.distance < 1e-6) return light.copyWith(tilt: 0);
      final turn =
          90 - way.direction * radians2Degrees + look.sight.turn - turned;
      return light.copyWith(
        turn: turn.near(light.turn).inTenths,
        tilt: tilt.inTenths,
      );
    }

    return KnobGrips(
      children: [
        if (isChosen)
          HandleLines([
            // One path with the line: Flutter 3.50 draws a large circle by
            // itself wrong on AMD cards on Linux (flutter/flutter#196997). It
            // can stay one path when Flutter 3.52 has put that right.
            Path()
              ..addOval(Rect.fromCircle(center: middle, radius: level))
              ..addPolygon([middle, at(edit.value)], false),
          ]),
        KnobGrip(
          key: const ValueKey("sun"),
          edit,
          icon: Icons.wb_sunny_rounded,
          at: at,
          move: move,
        ),
      ],
    );
  }
}

/// Lines over the slide that show where what is dragged goes.
class HandleLines extends StatelessWidget {
  /// Draws [paths].
  const HandleLines(this.paths, {super.key});

  /// The lines, where they are on the slide.
  final List<Path> paths;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: _LinesPainter(paths, KnobHandle.of(context).pixel),
    ),
  );
}

class _LinesPainter extends CustomPainter {
  const _LinesPainter(this.paths, this.pixel);

  final List<Path> paths;
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (width, color) in const [
      (3.0, Color(0x55191C23)),
      (1.4, StudioColors.accent),
    ]) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * pixel
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      for (final path in paths) {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => true;
}
