import "dart:math" as math;

import "package:material_ui/material_ui.dart";

/// The colour at [position] (0 to 1) of a path through [stops] in turn, on
/// straight lines in the OKLab colour space: the first stop at 0, the last
/// at 1, the others evenly between. Alpha goes along in a straight line.
Color rampOklab(List<Color> stops, double position) {
  if (stops.length == 1) return stops.single;
  final at = position.clamp(0.0, 1.0) * (stops.length - 1);
  final index = math.min(at.floor(), stops.length - 2);
  final from = _Oklab.of(stops[index]);
  final to = _Oklab.of(stops[index + 1]);
  final t = at - index;
  double lerp(double a, double b) => a + (b - a) * t;
  return _Oklab(
    lerp(from.l, to.l),
    lerp(from.a, to.a),
    lerp(from.b, to.b),
    lerp(from.alpha, to.alpha),
  ).color;
}

/// The colour at [position] (0 to 1, round) of a closed, smooth path
/// through [stops] in the OKLab colour space: a Catmull-Rom spline, so it
/// passes every stop without turning a corner.
Color smoothOklab(List<Color> stops, double position) {
  final count = stops.length;
  final at = (position % 1) * count;
  final index = at.floor();
  final t = at - index;
  _Oklab stop(int offset) => _Oklab.of(stops[(index + offset) % count]);
  final p0 = stop(-1 + count);
  final p1 = stop(0);
  final p2 = stop(1);
  final p3 = stop(2);
  double spline(double a, double b, double c, double d) =>
      0.5 *
      (2 * b +
          (-a + c) * t +
          (2 * a - 5 * b + 4 * c - d) * t * t +
          (-a + 3 * b - 3 * c + d) * t * t * t);
  return _Oklab(
    spline(p0.l, p1.l, p2.l, p3.l),
    spline(p0.a, p1.a, p2.a, p3.a),
    spline(p0.b, p1.b, p2.b, p3.b),
    spline(p0.alpha, p1.alpha, p2.alpha, p3.alpha),
  ).color;
}

/// [color] with its hue turned by [angle] radians in the OKLCh colour
/// space, keeping its lightness and colourfulness.
Color rotateHue(Color color, double angle) {
  final lab = _Oklab.of(color);
  final chroma = math.sqrt(lab.a * lab.a + lab.b * lab.b);
  final hue = math.atan2(lab.b, lab.a) + angle;
  return _Oklab(
    lab.l,
    chroma * math.cos(hue),
    chroma * math.sin(hue),
    lab.alpha,
  ).color;
}

/// How far apart [a] and [b] look: their distance in the OKLab colour
/// space, about 0.02 for a difference the eye just sees and 1 from black
/// to white. Alpha is left out.
double oklabDistance(Color a, Color b) {
  final from = _Oklab.of(a);
  final to = _Oklab.of(b);
  final l = from.l - to.l;
  final da = from.a - to.a;
  final db = from.b - to.b;
  return math.sqrt(l * l + da * da + db * db);
}

/// A colour in the OKLab colour space (Björn Ottosson, 2020).
class _Oklab {
  const _Oklab(this.l, this.a, this.b, this.alpha);

  factory _Oklab.of(Color color) {
    double linear(double channel) => channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
    final r = linear(color.r);
    final g = linear(color.g);
    final b = linear(color.b);
    final l = _cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final m = _cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final s = _cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return _Oklab(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
      color.a,
    );
  }

  final double l;
  final double a;
  final double b;
  final double alpha;

  /// The colour in sRGB, each channel clamped into its range.
  Color get color {
    final lp = l + 0.3963377774 * a + 0.2158037573 * b;
    final mp = l - 0.1055613458 * a - 0.0638541728 * b;
    final sp = l - 0.0894841775 * a - 1.2914855480 * b;
    final ll = lp * lp * lp;
    final mm = mp * mp * mp;
    final ss = sp * sp * sp;
    double gamma(double channel) {
      final value = channel <= 0.0031308
          ? 12.92 * channel
          : 1.055 * math.pow(channel, 1 / 2.4) - 0.055;
      return value.clamp(0.0, 1.0);
    }

    return Color.from(
      alpha: alpha.clamp(0.0, 1.0),
      red: gamma(4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss),
      green: gamma(-1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss),
      blue: gamma(-0.0041960863 * ll - 0.7034186147 * mm + 1.7076259010 * ss),
    );
  }

  static double _cbrt(double value) => value < 0
      ? -math.pow(-value, 1 / 3).toDouble()
      : math.pow(value, 1 / 3).toDouble();
}
