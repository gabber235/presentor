import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";

/// The light in a space: a sun from one side and the even light of a sky.
///
/// The page of the slide keeps its brightness in every light, so a drawing
/// that turns into a real thing does not get lighter or darker. What the
/// light changes is how the sides of things and their shadows look.
///
/// ```dart
/// yield room.shine(const Light(turn: -40, tilt: 50), 2.seconds);
/// ```
@immutable
class Light {
  /// Creates a light with a sun that stands [tilt] degrees from straight
  /// above the page and [turn] degrees around it.
  const Light({
    this.turn = -35,
    this.tilt = 45,
    this.sun = .7,
    this.sunColor = const Color(0xfffff6ea),
    this.flat = 0,
  });

  /// The light [t] of the way from [a] to [b]. A drawing has no sun of its
  /// own, so from or to one the sun stays where the other light has it.
  factory Light.lerp(Light a, Light b, double t) {
    if (t == 1) return b;
    double mix(double a, double b) => a + (b - a) * t;
    if (a.isFlat) return b.copyWith(flat: mix(a.flat, b.flat));
    if (b.isFlat) return a.copyWith(flat: mix(a.flat, b.flat));
    return Light(
      turn: mix(a.turn, b.turn),
      tilt: mix(a.tilt, b.tilt),
      sun: mix(a.sun, b.sun),
      sunColor: Color.lerp(a.sunColor, b.sunColor, t)!,
      flat: mix(a.flat, b.flat),
    );
  }

  /// No light at all, only the colours themselves: every surface looks as it
  /// does in a flat drawing, and nothing throws a shadow.
  static const page = Light(flat: 1);

  /// Degrees the sun stands around the page, 0 at its lower edge and 90 at
  /// its right.
  final double turn;

  /// Degrees from straight above the page: 0 is above it, 90 level with it.
  final double tilt;

  /// How much of the light on the page comes from the sun, from 0 for an
  /// overcast sky to 1 for hard shadows. The rest comes from all around.
  final double sun;

  /// The colour of the sun.
  final Color sunColor;

  /// How much every surface shows its own colour whatever the light is, from
  /// 0 for a real thing to 1 for a drawing.
  final double flat;

  /// Whether this light makes a thing look exactly like its drawing.
  bool get isFlat => flat == 1;

  /// This light with some values replaced.
  Light copyWith({
    double? turn,
    double? tilt,
    double? sun,
    Color? sunColor,
    double? flat,
  }) => Light(
    turn: turn ?? this.turn,
    tilt: tilt ?? this.tilt,
    sun: sun ?? this.sun,
    sunColor: sunColor ?? this.sunColor,
    flat: flat ?? this.flat,
  );

  /// The tween of a change from [begin] to [end].
  static Tween<Light> tween(Light begin, Light end) =>
      _LightTween(begin: begin, end: end);

  @override
  bool operator ==(Object other) =>
      other is Light &&
      other.turn == turn &&
      other.tilt == tilt &&
      other.sun == sun &&
      other.sunColor == sunColor &&
      other.flat == flat;

  @override
  int get hashCode => Object.hash(turn, tilt, sun, sunColor, flat);

  @override
  String toString() =>
      "Light(turn: $turn, tilt: $tilt, sun: $sun, flat: $flat)";
}

class _LightTween extends Tween<Light> {
  _LightTween({super.begin, super.end});

  @override
  Light lerp(double t) => Light.lerp(begin!, end!, t);
}
