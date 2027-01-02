/// Where in a picture a set of cells lies, in words.
class PicturePart {
  /// A part of a picture of [columns] by [rows] cells, still empty.
  PicturePart({required this.columns, required this.rows});

  /// How many cells the picture is wide.
  final int columns;

  /// How many cells the picture is high.
  final int rows;

  int _cells = 0;
  int _across = 0;
  int _down = 0;

  /// Adds the cell with the index [cell], counted row after row.
  void add(int cell) {
    _cells++;
    _across += cell % columns;
    _down += cell ~/ columns;
  }

  /// How many cells are in it.
  int get cells => _cells;

  /// Which share of the picture it covers.
  double get share => _cells / (columns * rows);

  /// Such as `at the top left, over 6% of the picture`.
  @override
  String toString() {
    if (share > 0.5) return "over ${_percent(share)} of the picture";
    final column = _third(_across / _cells, columns);
    final row = _third(_down / _cells, rows);
    final place = switch ((row, column)) {
      (1, 1) => "in the middle",
      (1, final column) => "on the ${_columns[column]}",
      (final row, 1) => "at the ${_rows[row]}",
      (final row, final column) => "at the ${_rows[row]} ${_columns[column]}",
    };
    return "$place, over ${_percent(share)} of the picture";
  }

  static const _columns = ["left", "middle", "right"];
  static const _rows = ["top", "middle", "bottom"];

  static int _third(double at, int of) => (at * 3 / of).floor().clamp(0, 2);

  static String _percent(double share) =>
      share < 0.01 ? "less than 1%" : "${(share * 100).round()}%";
}
