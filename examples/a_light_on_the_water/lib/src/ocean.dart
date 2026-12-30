import "dart:ui" as ui;

import "space.dart";

/// The sky and the sea at one hour, as linear colours.
class Hour {
  const Hour({
    required this.sun,
    required this.sunPower,
    required this.sunTint,
    required this.sunGlow,
    required this.zenith,
    required this.horizon,
    required this.cloud,
    required this.steep,
    required this.deep,
    required this.foam,
    required this.scatter,
    required this.exposure,
    required this.haze,
  });

  final V3 sun;
  final double sunPower;
  final V3 sunTint;
  final double sunGlow;
  final V3 zenith;
  final V3 horizon;
  final double cloud;
  final double steep;
  final V3 deep;
  final double foam;
  final V3 scatter;
  final double exposure;

  /// The distance at which the sea is mostly air.
  final double haze;

  Hour towards(Hour o, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return Hour(
      sun: sun.towards(o.sun, t).unit,
      sunPower: mix(sunPower, o.sunPower),
      sunTint: sunTint.towards(o.sunTint, t),
      sunGlow: mix(sunGlow, o.sunGlow),
      zenith: zenith.towards(o.zenith, t),
      horizon: horizon.towards(o.horizon, t),
      cloud: mix(cloud, o.cloud),
      steep: mix(steep, o.steep),
      deep: deep.towards(o.deep, t),
      foam: mix(foam, o.foam),
      scatter: scatter.towards(o.scatter, t),
      exposure: mix(exposure, o.exposure),
      haze: mix(haze, o.haze),
    );
  }
}

/// A light somewhere out there, too small to have a shape.
class Lamp {
  const Lamp(
    this.place,
    this.tint, {
    this.power = 0,
    this.width = 0,
    this.rag = 0,
    this.ragged = 0,
  });

  static const none = Lamp(V3(0, 9000, 10), V3.zero);

  final V3 place;
  final V3 tint;

  /// How much of it lies on the water.
  final double power;

  /// How wide the point itself is, in pixels.
  final double width;

  /// How far to the right of it the middle of a rag of cloud is, in radians.
  final double rag;

  /// How much there is of that cloud.
  final double ragged;
}

/// Draws the sea and the sky behind everything.
class Ocean {
  Ocean(ui.FragmentProgram program, ui.Image waves, ui.Image grain)
    : _shader = program.fragmentShader() {
    _shader
      ..setImageSampler(0, waves, filterQuality: ui.FilterQuality.low)
      ..setImageSampler(1, grain, filterQuality: ui.FilterQuality.low);
  }

  final ui.FragmentShader _shader;

  /// An edge no eye can see.
  static const beyondAll = 99.0;

  /// Draws the sea, or as much of it as is a [chart] in the colour of [paper].
  /// The paper shows the [waves] below it and is [printed]. The chart ends at
  /// the [edge], the logarithm of how far that is over how high the eye is.
  void draw(
    ui.Canvas canvas,
    Lens lens,
    Hour hour, {
    double seconds = 0,
    double chart = 0,
    Lamp lamp = Lamp.none,
    V3 paper = const V3(.80, .86, .85),
    double paperTile = 40,
    ui.Offset drift = ui.Offset.zero,
    double printed = 1,
    double waves = 1,
    double edge = beyondAll,
  }) {
    var at = 0;
    void set(V3 v, double w) {
      for (final value in [v.x, v.y, v.z, w]) {
        _shader.setFloat(at++, value);
      }
    }

    set(lens.right, lens.focal);
    set(lens.up, seconds);
    set(lens.ahead, chart);
    set(lens.eye, hour.haze);
    set(hour.sun, hour.sunPower);
    set(hour.sunTint, hour.sunGlow);
    set(hour.zenith, hour.cloud);
    set(hour.horizon, hour.steep);
    set(hour.deep, hour.foam);
    set(hour.scatter, hour.exposure);
    set(lamp.place, lamp.power);
    set(lamp.tint, lamp.width);
    set(paper, paperTile);
    set(V3(drift.dx, drift.dy, waves), printed);
    set(V3(edge, lamp.rag, lamp.ragged), 0);
    canvas.drawRect(
      const ui.Rect.fromLTWH(-30, -30, 1980, 1140),
      ui.Paint()..shader = _shader,
    );
  }
}
