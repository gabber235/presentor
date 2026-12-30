import "dart:ui";

import "package:flutter/foundation.dart";
import "package:presentor_3d/src/axes.dart";
import "package:presentor_3d/src/shot.dart";
import "package:vector_math/vector_math.dart" show Vector3;

/// From where a space is seen in one picture, for drawing something behind
/// its solids that belongs to the same world, such as a sky or a sea.
///
/// Points are x, y and z of the slide, and directions have a length of 1.
@immutable
class Viewpoint {
  const Viewpoint._(this._sight, this.size);

  final Sight _sight;

  /// The size of the picture.
  final Size size;

  static (double, double, double) _way(Vector3 way) => (way.x, way.z, way.y);

  /// Where the camera is.
  (double, double, double) get eye =>
      _way(_sight.eye.scaled(1 / unitsPerPixel));

  /// Which way it looks.
  (double, double, double) get ahead => _way(-_sight.back);

  /// What is to the right in the picture.
  (double, double, double) get right => _way(_sight.right);

  /// What is up in the picture.
  (double, double, double) get up => _way(_sight.up);

  /// How far apart two things are in the picture, in pixels, that are as far
  /// apart as they are from the camera.
  double get focal => size.height * _sight.distance / _sight.height;

  /// Where the point [x], [y], [z] is in the picture, or null when it is
  /// behind the camera.
  Offset? project(double x, double y, double z) =>
      _sight.project(enginePoint(x, y, z), size)?.$1;
}

/// The view that a space has in a picture of [size].
@internal
Viewpoint viewpointOf(Sight sight, Size size) => Viewpoint._(sight, size);
