import "package:flutter/animation.dart";
import "package:flutter/foundation.dart";
import "package:presentor_3d/src/shape.dart";

/// The even light from all around: what shines from straight above, from the
/// horizon and from below.
@immutable
class Sky {
  /// Creates a sky of three colours. What it is in between blends over.
  const Sky({
    required this.zenith,
    required this.horizon,
    required this.ground,
  });

  /// The sky [t] of the way from [a] to [b].
  factory Sky.lerp(Sky a, Sky b, double t) => Sky(
    zenith: Color.lerp(a.zenith, b.zenith, t)!,
    horizon: Color.lerp(a.horizon, b.horizon, t)!,
    ground: Color.lerp(a.ground, b.ground, t)!,
  );

  /// Daylight indoors: a trace of blue from above and of warmth from below.
  static const day = Sky(
    zenith: Color.from(alpha: 1, red: .935741, green: .968577, blue: 1.025928),
    horizon: Color(0xffffffff),
    ground: Color.from(alpha: 1, red: .809468, green: .785777, blue: .761112),
  );

  /// The colour of the light from straight above the page.
  final Color zenith;

  /// The colour of the light from beside the page.
  final Color horizon;

  /// The colour of the light from below, which the ground throws back.
  final Color ground;

  /// This sky with some colours replaced.
  Sky copyWith({Color? zenith, Color? horizon, Color? ground}) => Sky(
    zenith: zenith ?? this.zenith,
    horizon: horizon ?? this.horizon,
    ground: ground ?? this.ground,
  );

  @override
  bool operator ==(Object other) =>
      other is Sky &&
      other.zenith == zenith &&
      other.horizon == horizon &&
      other.ground == ground;

  @override
  int get hashCode => Object.hash(zenith, horizon, ground);

  @override
  String toString() => "Sky($zenith, $horizon, $ground)";
}

/// The light in a space: a sun from one side and the even light of a sky.
///
/// The page of the slide keeps its brightness in every light of a [power] of
/// 1, so a drawing that turns into a real thing does not get lighter or
/// darker. What the light changes is how the sides of things and their shadows
/// look. With less power it gets darker, down to a night in which only the
/// lamps in the shapes shine ([Shape.lamp]).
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
    this.soft = .573,
    this.sky = Sky.day,
    this.power = 1,
    this.film = 0,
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
      soft: mix(a.soft, b.soft),
      sky: Sky.lerp(a.sky, b.sky, t),
      power: mix(a.power, b.power),
      film: mix(a.film, b.film),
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

  /// How many degrees of the sky the sun fills, which is how soft its shadows
  /// get with the distance to what throws them: about .5 for the real sun, 12
  /// for one behind haze.
  final double soft;

  /// The light from all around.
  final Sky sky;

  /// How strong the sun and the sky are together. Below 1 it is darker than
  /// the slide; at half and less the picture shows dark things the way film
  /// does, which keeps what is hardly lit apart from black.
  final double power;

  /// How much the picture shows light the way film does, from 0 to 1. Film
  /// keeps the shade soft and never burns out, so it takes more [power]: the
  /// page itself gets darker than the slide with it.
  final double film;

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
    double? soft,
    Sky? sky,
    double? power,
    double? film,
    double? flat,
  }) => Light(
    turn: turn ?? this.turn,
    tilt: tilt ?? this.tilt,
    sun: sun ?? this.sun,
    sunColor: sunColor ?? this.sunColor,
    soft: soft ?? this.soft,
    sky: sky ?? this.sky,
    power: power ?? this.power,
    film: film ?? this.film,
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
      other.soft == soft &&
      other.sky == sky &&
      other.power == power &&
      other.film == film &&
      other.flat == flat;

  @override
  int get hashCode =>
      Object.hash(turn, tilt, sun, sunColor, soft, sky, power, film, flat);

  @override
  String toString() =>
      "Light(turn: $turn, tilt: $tilt, sun: $sun, power: $power, flat: $flat)";
}

class _LightTween extends Tween<Light> {
  _LightTween({super.begin, super.end});

  @override
  Light lerp(double t) => Light.lerp(begin!, end!, t);
}
