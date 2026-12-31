part of "../shape.dart";

/// A finished model in a shape, in the engine's axes about its solid.
@internal
@immutable
class ModelForm {
  /// Creates the form of [part] in [asset] at [place].
  const ModelForm({
    required this.asset,
    required this.part,
    required this.place,
    this.tint = const Color(0xffffffff),
  });

  /// The key of the asset.
  final String asset;

  /// The name of the part, or null for all of it.
  final String? part;

  /// Where it stands and how large one unit of it is.
  final Matrix4 place;

  /// The glass its colours are seen through.
  final Color tint;

  /// This model moved by [transform].
  ModelForm moved(Matrix4 transform) => ModelForm(
    asset: asset,
    part: part,
    place: transform * place as Matrix4,
    tint: tint,
  );

  /// This model behind one more glass, of the colour [other].
  ModelForm tinted(Color other) => ModelForm(
    asset: asset,
    part: part,
    place: place,
    tint: tint.through(other),
  );

  @override
  String toString() =>
      part == null ? 'the model "$asset"' : '"$part" of the model "$asset"';
}

class _ModelShape extends Shape {
  const _ModelShape(this.asset, {this.part, this.scale = 100});

  final String asset;
  final String? part;

  /// Pixels per unit of the model.
  final double scale;

  @override
  bool get hasFace => false;

  @override
  List<Piece> get pieces => const [];

  @override
  List<(Path, Surface)> get footprint => const [];

  @override
  List<ModelForm> get models {
    final size = scale * unitsPerPixel;
    return [
      ModelForm(
        asset: asset,
        part: part,
        place: Matrix4.diagonal3Values(size, size, size),
      ),
    ];
  }

  @override
  double get rise => 1;

  @override
  bool operator ==(Object other) =>
      other is _ModelShape &&
      other.asset == asset &&
      other.part == part &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(asset, part, scale);
}
