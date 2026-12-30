import "dart:math";

/// [count] numbers from [from] to [to], evenly apart.
List<double> steps(double from, double to, int count) => [
  for (var i = 0; i < count; i++) from + (to - from) * i / (count - 1),
];

/// A line through points that never swings past them, as a draughtsman draws it
/// along a bent ruler.
class Ruler {
  /// The line through [points], from left to right.
  Ruler(this.points) {
    final n = points.length;
    final slopes = [
      for (var i = 0; i < n - 1; i++)
        (points[i + 1].$2 - points[i].$2) / _wide(i),
    ];
    _leans = List.filled(n, 0);
    for (var i = 1; i < n - 1; i++) {
      final a = slopes[i - 1];
      final b = slopes[i];
      if (a * b <= 0) continue;
      final before = 2 * _wide(i) + _wide(i - 1);
      final after = _wide(i) + 2 * _wide(i - 1);
      _leans[i] = (before + after) / (before / a + after / b);
    }
    _leans[0] = _end(_wide(0), _wide(1), slopes[0], slopes[1]);
    _leans[n - 1] = _end(
      _wide(n - 2),
      _wide(n - 3),
      slopes[n - 2],
      slopes[n - 3],
    );
  }

  final List<(double, double)> points;
  late final List<double> _leans;

  double _wide(int i) => points[i + 1].$1 - points[i].$1;

  static double _end(double h0, double h1, double s0, double s1) {
    final lean = ((2 * h0 + h1) * s0 - h0 * s1) / (h0 + h1);
    if (lean.sign != s0.sign) return 0;
    if (s0.sign != s1.sign && lean.abs() > 3 * s0.abs()) return 3 * s0;
    return lean;
  }

  double at(double x) {
    var i = 0;
    while (i < points.length - 2 && points[i + 1].$1 < x) {
      i++;
    }
    final wide = _wide(i);
    final t = ((x - points[i].$1) / wide).clamp(0.0, 1.0);
    final u = 1 - t;
    return points[i].$2 * (1 + 2 * t) * u * u +
        _leans[i] * wide * t * u * u +
        points[i + 1].$2 * t * t * (3 - 2 * t) -
        _leans[i + 1] * wide * t * t * u;
  }
}

/// Straight lines through [points], level beyond both ends.
double between(double x, List<(double, double)> points) {
  if (x <= points.first.$1) return points.first.$2;
  for (var i = 1; i < points.length; i++) {
    final (from, low) = points[i - 1];
    final (to, high) = points[i];
    if (x <= to) return low + (high - low) * (x - from) / (to - from);
  }
  return points.last.$2;
}

extension Signed on double {
  /// To the power of [n], keeping its sign.
  double root(double n) => sign * pow(abs(), n).toDouble();
}
