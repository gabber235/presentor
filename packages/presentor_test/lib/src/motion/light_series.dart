import "dart:math";
import "dart:typed_data";

import "package:presentor_test/src/motion/light_grid.dart";
import "package:presentor_test/src/motion/picture_part.dart";

/// The last frames of a series of [LightGrid]s with how each cell changed, and
/// how much the picture changed over the whole series.
///
/// Only the last [kept] frames stay in memory, so a series can be as long as a
/// film.
class LightSeries {
  /// How many frames stay in memory.
  static const kept = 24;

  /// How much the light of a cell changes at least when something moves there.
  static const movingChange = 0.3;

  final _frames = <int, Float32List>{};
  final _changes = <int, Float32List>{};
  LightGrid? _shape;

  /// The mean change of a cell from the frame before, for every frame but the
  /// first.
  final List<double> steps = [];

  /// Which share of the cells moved since the frame before, for every frame
  /// but the first.
  final List<double> moving = [];

  /// How many frames there are.
  int get length => _length;
  int _length = 0;

  /// How many cells a frame is wide.
  int get columns => _shape?.columns ?? 0;

  /// How many cells a frame is high.
  int get rows => _shape?.rows ?? 0;

  /// How many cells a frame has.
  int get cells => columns * rows;

  /// A part of the picture, still empty.
  PicturePart get part => PicturePart(columns: columns, rows: rows);

  /// Adds the next frame.
  ///
  /// Throws an [ArgumentError] when it is not as large as the frames before.
  void add(LightGrid grid) {
    final shape = _shape ??= grid;
    if (grid.columns != shape.columns || grid.rows != shape.rows) {
      throw ArgumentError(
        "Every frame of a series has the same size: "
        "${shape.columns} by ${shape.rows} cells, not "
        "${grid.columns} by ${grid.rows}",
      );
    }
    _frames[_length] = grid.light;
    if (_frames[_length - 1] case final before?) _compare(before, grid.light);
    _length++;
    _frames.remove(_length - kept - 1);
    _changes.remove(_length - kept - 1);
  }

  void _compare(Float32List before, Float32List now) {
    final change = Float32List(now.length);
    var sum = 0.0;
    var moved = 0;
    for (var cell = 0; cell < now.length; cell++) {
      final by = now[cell] - before[cell];
      change[cell] = by;
      sum += by.abs();
      if (by.abs() > movingChange) moved++;
    }
    _changes[_length] = change;
    steps.add(sum / now.length);
    moving.add(moved / now.length);
  }

  /// The light of [frame], one of the last [kept].
  Float32List light(int frame) => _frames[frame]!;

  /// How the light of every cell changed from the frame before [frame], one of
  /// the last [kept].
  Float32List change(int frame) => _changes[frame]!;

  /// The mean change of a cell from the frame before [frame], or 0 outside the
  /// series.
  double step(int frame) =>
      frame < 1 || frame >= _length ? 0 : steps[frame - 1];

  /// The largest [step] of the frames from [first] through [last].
  double most(int first, int last) {
    var most = 0.0;
    for (var frame = first; frame <= last; frame++) {
      most = max(most, step(frame));
    }
    return most;
  }

  /// Whether the whole picture moves in every frame from [first] through
  /// [last], as when a camera turns, and not only a part of it.
  bool movesWhole(int first, int last) {
    if (first < 1 || last >= _length) return false;
    for (var frame = first; frame <= last; frame++) {
      if (moving[frame - 1] < 0.4 || steps[frame - 1] < movingChange) {
        return false;
      }
    }
    return true;
  }

  /// Whether enough of the picture moves, at about the same pace, in every
  /// frame from [first] through [last].
  bool movesEvenly(int first, int last) {
    if (first < 1 || last >= length) return false;
    var least = double.infinity;
    for (var frame = first; frame <= last; frame++) {
      if (moving[frame - 1] < 0.05) return false;
      least = min(least, step(frame));
    }
    return least >= 0.1 && most(first, last) <= 2 * least;
  }
}
