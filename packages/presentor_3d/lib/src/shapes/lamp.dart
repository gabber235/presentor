part of "../shape.dart";

/// A light in a shape, in the engine's axes about its solid.
@internal
@immutable
class LampForm {
  /// Creates a light at [place].
  const LampForm({
    required this.place,
    required this.color,
    required this.strength,
    required this.radius,
    required this.reach,
    this.panel,
  });

  /// Where it stands. A panel shines out of the page there.
  final Matrix4 place;

  /// Its colour.
  final Color color;

  /// How bright it is: at 1 it lights white paper 100 pixels away as bright
  /// as the page is.
  final double strength;

  /// How large it is, in pixels, which softens its shadows.
  final double radius;

  /// How many pixels away its light has faded.
  final double reach;

  /// The size of the panel it is, or null for a lamp that shines all around.
  final Size? panel;

  /// This light moved by [transform].
  LampForm moved(Matrix4 transform) => LampForm(
    place: transform * place as Matrix4,
    color: color,
    strength: strength,
    radius: radius,
    reach: reach,
    panel: panel,
  );
}

class _LampShape extends Shape {
  const _LampShape({
    this.color = const Color(0xffffffff),
    this.strength = 1,
    this.radius = 3,
    this.reach = 1500,
  }) : panel = null;

  const _LampShape.panel(
    double width,
    double height, {
    this.color = const Color(0xffffffff),
    this.strength = 1,
    this.reach = 1500,
  }) : panel = (width, height),
       radius = 0;

  final Color color;
  final double strength;
  final double radius;
  final double reach;
  final (double, double)? panel;

  @override
  bool get hasFace => false;

  @override
  List<Piece> get pieces => const [];

  @override
  List<(Path, Surface)> get footprint => const [];

  @override
  List<RoughForm> get rough => const [];

  @override
  double get rise => 0;

  @override
  List<LampForm> get lamps => [
    LampForm(
      place: Matrix4.identity(),
      color: color,
      strength: strength,
      radius: radius,
      reach: reach,
      panel: switch (panel) {
        null => null,
        (final width, final height) => Size(width, height),
      },
    ),
  ];

  @override
  bool operator ==(Object other) =>
      other is _LampShape &&
      other.color == color &&
      other.strength == strength &&
      other.radius == radius &&
      other.reach == reach &&
      other.panel == panel;

  @override
  int get hashCode => Object.hash(color, strength, radius, reach, panel);
}
