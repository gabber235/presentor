import "dart:typed_data";

/// How light a picture is, in a grid of cells: all the motion check
/// (`MotionWatch`) looks at, whatever the picture came from and however
/// large it was.
///
/// A cell is the mean of every dot in it, so an edge that crosses a dot, or
/// the noise a film's compression leaves, hardly shows.
class LightGrid {
  /// The grid of [columns] by [rows] cells that holds [light], row after row,
  /// each from 0 for black to 255 for white.
  LightGrid(this.light, {required this.columns, required this.rows}) {
    if (light.length == columns * rows) return;
    throw ArgumentError(
      "A grid of $columns by $rows holds ${columns * rows} cells, "
      "not ${light.length}",
    );
  }

  /// The grid of a picture of [width] by [height] dots in [rgba], four bytes a
  /// dot, [columns] cells wide with cells about as high as they are wide.
  factory LightGrid.ofRgba(
    Uint8List rgba, {
    required int width,
    required int height,
    int columns = standardColumns,
  }) {
    if (rgba.length != width * height * 4) {
      throw ArgumentError(
        "A picture of $width by $height has ${width * height * 4} bytes, "
        "not ${rgba.length}",
      );
    }
    final across = columns.clamp(1, width);
    final down = (height * across / width).round().clamp(1, height);
    final light = Float32List(across * down);
    for (var row = 0; row < down; row++) {
      final top = row * height ~/ down;
      final bottom = (row + 1) * height ~/ down;
      for (var column = 0; column < across; column++) {
        final left = column * width ~/ across;
        final right = (column + 1) * width ~/ across;
        var sum = 0;
        for (var y = top; y < bottom; y++) {
          for (var x = left; x < right; x++) {
            final dot = (y * width + x) * 4;
            sum += 299 * rgba[dot] + 587 * rgba[dot + 1] + 114 * rgba[dot + 2];
          }
        }
        light[row * across + column] =
            sum / (1000 * (bottom - top) * (right - left));
      }
    }
    return LightGrid(light, columns: across, rows: down);
  }

  /// The grids that [bytesOf] made [bytes] of, [columns] by [rows] cells each.
  static List<LightGrid> ofBytes(
    Uint8List bytes, {
    required int columns,
    required int rows,
  }) {
    final cells = Uint8List.fromList(bytes).buffer.asFloat32List();
    final size = columns * rows;
    return [
      for (var at = 0; at < cells.length; at += size)
        LightGrid(
          Float32List.sublistView(cells, at, at + size),
          columns: columns,
          rows: rows,
        ),
    ];
  }

  /// The light of [grids] one after the other, for [ofBytes] on the same
  /// computer.
  static Uint8List bytesOf(Iterable<LightGrid> grids) {
    final bytes = BytesBuilder(copy: false);
    for (final LightGrid(:light) in grids) {
      bytes.add(
        light.buffer.asUint8List(light.offsetInBytes, light.lengthInBytes),
      );
    }
    return bytes.takeBytes();
  }

  /// How many cells wide a grid is unless asked otherwise. The limits of the
  /// motion check were found with it.
  static const standardColumns = 80;

  /// The light of every cell, row after row, from 0 to 255.
  final Float32List light;

  /// How many cells wide it is.
  final int columns;

  /// How many cells high it is.
  final int rows;
}
