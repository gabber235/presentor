import "dart:math";
import "dart:typed_data";

import "package:presentor_test/src/motion/light_series.dart";

/// The light of the last [window] frames of a series, added up for every cell:
/// what tells light that goes back and forth from things that move.
class RecentLight {
  /// Looks at [series].
  RecentLight(this.series);

  /// The frames.
  final LightSeries series;

  /// How many frames are added up.
  static const window = 12;

  static const _reach = 2;

  /// How much each cell changed from frame to frame.
  late final Float64List change = Float64List(series.cells);

  /// How much each cell differed from two frames before, which is little for
  /// light that goes back and forth.
  late final Float64List back = Float64List(series.cells);

  late final _light = Float64List(series.cells);
  late final _contrast = Float64List(series.cells);

  /// [change] with the cells around each.
  Float64List get changeAround => _changeAround ??= around(change);
  Float64List? _changeAround;

  /// [back] with the cells around each.
  Float64List get backAround => _backAround ??= around(back);
  Float64List? _backAround;

  /// Whether there are enough frames to judge.
  bool get isFull => series.length > window + 1;

  /// Adds the frame that came last and drops the one that is too old.
  void look() {
    final now = series.length - 1;
    if (now < 2) return;
    _changeAround = null;
    _backAround = null;
    _count(now, 1);
    if (now - window >= 2) _count(now - window, -1);
  }

  void _count(int frame, int times) {
    final changed = series.change(frame);
    final before = series.change(frame - 1);
    final light = series.light(frame);
    for (var cell = 0; cell < changed.length; cell++) {
      change[cell] += times * changed[cell].abs();
      back[cell] += times * (changed[cell] + before[cell]).abs();
      _light[cell] += times * light[cell];
      _contrast[cell] += times * _edge(light, cell);
    }
  }

  /// How much of the picture stays in place, for every cell with those around
  /// it: near 1 when the frames laid over each other are as sharp as each of
  /// them, and less the more of it moves.
  Float64List staying() {
    final together = around(
      Float64List.fromList([
        for (var cell = 0; cell < _light.length; cell++) _edge(_light, cell),
      ]),
    );
    final single = around(_contrast);
    const flat = 0.3 * window;
    return Float64List.fromList([
      for (var cell = 0; cell < single.length; cell++)
        (together[cell] + flat) / (single[cell] + flat),
    ]);
  }

  /// How much [cell] differs from the cells to its right and below it.
  double _edge(List<double> light, int cell) {
    final columns = series.columns;
    final right = (cell + 1) % columns == 0 ? cell : cell + 1;
    final below = cell + columns < light.length ? cell + columns : cell;
    return ((light[right] - light[cell]).abs() +
            (light[below] - light[cell]).abs()) /
        2;
  }

  /// Which share of the cells in and around every cell [holds] is true for.
  Float64List shareAround(bool Function(int cell) holds) => around(
    Float64List.fromList([
      for (var cell = 0; cell < series.cells; cell++)
        if (holds(cell)) 1 else 0,
    ]),
  );

  /// The mean of every cell of [values] and the cells around it.
  Float64List around(Float64List values) {
    final columns = series.columns;
    final rows = series.rows;
    final across = Float64List(values.length);
    for (var row = 0; row < rows; row++) {
      _slide(values, across, row * columns, 1, columns);
    }
    final both = Float64List(values.length);
    for (var column = 0; column < columns; column++) {
      _slide(across, both, column, columns, rows);
    }
    return both;
  }

  static void _slide(
    Float64List from,
    Float64List to,
    int start,
    int every,
    int count,
  ) {
    var sum = 0.0;
    var held = 0;
    for (var at = 0; at < min(_reach, count); at++) {
      sum += from[start + at * every];
      held++;
    }
    for (var at = 0; at < count; at++) {
      if (at + _reach < count) {
        sum += from[start + (at + _reach) * every];
        held++;
      }
      if (at - _reach - 1 >= 0) {
        sum -= from[start + (at - _reach - 1) * every];
        held--;
      }
      to[start + at * every] = sum / held;
    }
  }
}
